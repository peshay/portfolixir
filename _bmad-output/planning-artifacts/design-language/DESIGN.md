---
title: Portfolixir DESIGN.md
status: final
created: 2026-06-12
updated: 2026-08-05
name: Portfolixir
description: Self-hosted portfolio tracker. Dense, calm, data-first LiveView surface with one accent at a time — violet, teal, or coral, all derived from the logo.
colors:
  # Logo-derived brand gradient stops (used together only in the .stat top bar)
  brand-violet-1: '#a78bfa'
  brand-violet-2: '#7c3aed'
  brand-teal-1: '#2dd4bf'
  brand-teal-2: '#0f766e'
  brand-coral-1: '#fdba74'
  brand-coral-2: '#e11d48'
  # The active accent. This is the token every component references; it is an
  # ALIAS that [data-accent] re-points at one of the three variants below
  # (app.css:17-18, 166-167). Violet is the default shown here. Components must
  # reference {colors.accent} / {colors.accent-soft}, never a named variant —
  # referencing accent-violet directly is what hard-codes an accent.
  accent: '#7c3aed'
  accent-soft: '#ede9fe'
  accent-dark: '#a78bfa'
  accent-soft-dark: 'rgb(167 139 250 / 0.16)'
  # The three switchable accent variants (one active at a time via [data-accent]).
  # -soft-dark values keep rgb()-with-alpha notation deliberately (translucency is essential) — a known deviation from the hex-only spec.
  accent-violet: '#7c3aed'
  accent-violet-soft: '#ede9fe'
  accent-violet-dark: '#a78bfa'
  accent-violet-soft-dark: 'rgb(167 139 250 / 0.16)'
  accent-teal: '#0f766e'
  accent-teal-soft: '#ccfbf1'
  accent-teal-dark: '#2dd4bf'
  accent-teal-soft-dark: 'rgb(45 212 191 / 0.16)'
  # Darkened from #e11d48 on 2026-10-03 (Sprint 18 pick H5, issue 908): the
  # same hue one step darker, the smallest step that clears 4.5:1 as body
  # text on every light surface — Colors, the computed contrast table.
  # brand-coral-2 above keeps #e11d48 for the logo gradient.
  accent-coral: '#ce1b42'
  accent-coral-soft: '#ffe4e6'
  accent-coral-dark: '#fb7185'
  accent-coral-soft-dark: 'rgb(225 29 72 / 0.16)'
  # Semantic
  # One green and one red (2026-11-03, Sprint 23 C2, plan D-11, board
  # ux-design-2026-11-02-sprint23/04-number-colours pick Q7 C): positive and
  # danger are ALIASES of the brand teal and coral — app.css declares
  # var(--color-accent-teal) / var(--color-accent-coral) in all four theme
  # blocks — and never re-key with [data-accent]. Were #047857 / #34d399
  # (positive) and #b91c1c (danger, light) until then.
  positive: '#0f766e'
  positive-dark: '#2dd4bf'
  # Darkened from #dc2626 to #b91c1c on 2026-08-05 (designer, owner-delegated)
  # to close the danger-tint gate — Colors → the danger-tint gate; the brand
  # coral since 2026-11-03 (above), 4.53:1 on the danger tint.
  danger: '#ce1b42'
  danger-dark: '#fb7185'
  warning: '#b45309'
  warning-dark: '#fbbf24'
  # Tint behind warning notes. Light-only in app.css today — see Colors (defect).
  warning-soft: '#fffbeb'
  # Decided 2026-08-05 by the designer (owner-delegated call), following the
  # -soft-dark idiom of the accent tokens: the dark hue at 0.16 translucency.
  # rgb(251 191 36) is {colors.warning-dark}. Not in app.css yet — see Colors.
  warning-soft-dark: 'rgb(251 191 36 / 0.16)'
  # Tint behind problem-severity notes. NOT a new hue: these are the values
  # `.alert-error` already renders (app.css:1167-1171), which borrows
  # --color-accent-coral-soft (app.css:16 / 81 / 142) for a semantic role.
  # Named here so {components.data-note}.problem stops referencing an
  # accent-variant token. The pairing failed at 4.02:1 while {colors.danger} was
  # #dc2626; with the darkened token it measures 5.39:1 — Colors → the
  # danger-tint gate. The 4.02:1 failure is still live in the build until the
  # token lands there.
  danger-soft: '#ffe4e6'
  danger-soft-dark: 'rgb(225 29 72 / 0.16)'
  # buy marker reuses positive in light mode (the brand teal since 2026-11-03, 5.11:1 on the chart frame, {colors.bg}); the dark pair and tx-sell are not painted: the build uses --color-positive (#2dd4bf dark) and --color-danger
  tx-buy: '#0f766e'
  tx-buy-dark: '#10b981'
  tx-sell: '#ef4444'
  tx-sell-dark: '#ef4444'
  # logo-plate stays constant white in every theme (issue 449). on-accent no
  # longer does: white on the dark accent fills measures 1.86–2.72:1 (Colors,
  # computed table). Decided 2026-08-05 — light #ffffff, dark #0b0f14.
  on-accent: '#ffffff'
  on-accent-dark: '#0b0f14'
  logo-plate: '#ffffff'
  # Surfaces — light
  bg: '#f6f7fa'
  bg-elevated: '#ffffff'
  bg-muted: '#eef1f6'
  sidebar: '#fbfaff'
  sidebar-sheen: 'rgb(255 255 255 / 0.68)'
  chart-surface: '#ffffff'
  border: '#e4e8ef'
  border-strong: '#cdd4df'
  hover: '#f0f3f8'
  # INTENDED as an alias of the ACTIVE accent-*-soft. It is not one in the
  # build: --color-selected is a literal in :root (app.css:30), the dark media
  # query (93) and both [data-theme] blocks (124, 154), and never appears
  # inside a [data-accent] block (165-177), which set only --color-accent and
  # --color-accent-soft. Under teal or coral every selected row stays violet.
  # Filed as issue #644; listed under Colors → Violations. Violet default shown.
  selected: '#ede9fe'
  text: '#0e141b'
  text-muted: '#5a6577'
  text-soft: '#8b7f9f'
  text-subtle: '#94a0b4'
  # Surfaces — dark
  bg-dark: '#0b0f14'
  bg-elevated-dark: '#131a23'
  bg-muted-dark: '#1a2230'
  sidebar-dark: '#0e141b'
  sidebar-sheen-dark: 'rgb(167 139 250 / 0.06)'
  chart-surface-dark: '#131a23'
  border-dark: '#222b38'
  border-strong-dark: '#2d3848'
  hover-dark: '#1b2533'
  selected-dark: '#1f2c42'
  text-dark: '#e6eaf1'
  text-muted-dark: '#8b97a8'
  text-soft-dark: '#c4b5fd'
  text-subtle-dark: '#5c667a'
typography:
  body:
    fontFamily: 'Inter, ui-sans-serif, system-ui'
    fontSize: 13px
    lineHeight: '1.4'
  page-title:
    fontFamily: 'Inter'
    fontSize: 'clamp(28px, 4vw, 42px)'
    fontWeight: '780'
    lineHeight: '1.15'
  section-title:
    fontFamily: 'Inter'
    fontSize: 20px
    fontWeight: '700'
    lineHeight: '1.15'
  subsection-title:
    fontFamily: 'Inter'
    fontSize: 16px
    fontWeight: '680'
    lineHeight: '1.15'
  topbar-title:
    fontFamily: 'Inter'
    fontSize: 15px
    fontWeight: '760'
    lineHeight: '1.15'
  stat-value:
    fontFamily: 'Inter'
    fontSize: 30px
    fontWeight: '700'
    lineHeight: '1'
    letterSpacing: -0.01em
  stat-label:
    fontFamily: 'Inter'
    fontSize: 12px
    fontWeight: '650'
    letterSpacing: 0.04em
  nav-label:
    fontFamily: 'Inter'
    fontSize: 12.5px
  nav-group-head:
    fontFamily: 'Inter'
    fontSize: 10.5px
    fontWeight: '700'
    letterSpacing: 0.08em
  table-cell:
    fontFamily: 'Inter'
    fontSize: 13px
  table-head:
    fontFamily: 'Inter'
    fontSize: 12px
    fontWeight: '740'
  control-label:
    fontFamily: 'Inter'
    fontSize: 12px
    fontWeight: '500'
    letterSpacing: 0.04em
  mono-data:
    fontFamily: '"JetBrains Mono", "SF Mono", ui-monospace'
    fontSize: 12px
  chart-axis:
    fontFamily: '"JetBrains Mono", ui-monospace'
    fontSize: 9px
rounded:
  sm: 6px
  md: 8px
  lg: 12px
  full: 9999px
spacing:
  # 4px scale, as built (app.css:51-58). Pinned by
  # test/invariants/css_spacing_scale_test.exs — tokens AND adoption.
  # Every margin, padding and gap uses a step; no ad-hoc px, no rem drift.
  '1': 4px
  '2': 8px
  '3': 12px
  '4': 16px
  '5': 20px
  '6': 24px
  '7': 32px
  '8': 48px
  # Structural constants that are not on the scale by design.
  sidebar-width: 220px
  sidebar-rail: 72px
  topbar-height: 52px
  section-pad-block: 'clamp(18px, 2.4vw, 28px)'
  section-pad-inline: 'clamp(16px, 2.4vw, 28px)'
  panel-pad: 'clamp(18px, 3vw, 26px)'
  # Breakpoints and target sizes, tokenised 2026-08-05 so both spines can
  # reference them instead of repeating literals. Values as built:
  # app.css:1200 (900), 2005/2175/2344 (720), 1271 (560), 4606-4613 (44px).
  # No --space-bp-* custom properties exist in app.css — media-query
  # conditions cannot read custom properties, so these are tokens of record
  # for the documents, and the stylesheet keeps the literals.
  bp-sidebar: 900px
  bp-dialog: 720px
  bp-density: 560px
  touch-target: 44px
  density-control: 34px
shadows:
  # As built (app.css:42-45 light; 99-101 dark media; 130-132 [data-theme=light];
  # 160-162 [data-theme=dark]). Dark swaps the slate tint for black at higher
  # opacity because tonal contrast carries less there.
  sm:
    light: '0 1px 2px rgb(15 23 42 / 0.05)'
    # Decided 2026-08-05 (designer, owner-delegated) by the idiom of the three
    # shipped dark values: black replaces the slate tint, the blur grows by the
    # same proportion md's does (22 → 28px, +27%; 2 → 3px rounded), and the
    # opacity takes md's 0.5 because sm and md are the two levels that land on
    # {colors.bg-elevated-dark} — panel and sidebar sit on the canvas. Not in
    # app.css yet; the light-only token is a live defect, see Violations.
    dark: '0 1px 3px rgb(0 0 0 / 0.5)'
  md:
    light: '0 10px 22px rgb(15 23 42 / 0.10)'
    dark: '0 10px 28px rgb(0 0 0 / 0.5)'
  panel:
    light: '0 18px 44px rgb(15 23 42 / 0.08)'
    dark: '0 18px 44px rgb(0 0 0 / 0.32)'
  sidebar:
    light: '0 20px 60px rgb(15 23 42 / 0.16)'
    dark: '0 20px 60px rgb(0 0 0 / 0.42)'
components:
  stat-card:
    background: 'color-mix(in srgb, {colors.bg-elevated} 94%, transparent)'
    border: '1px solid {colors.border}'
    radius: '{rounded.lg}'
    shadow: '{shadows.panel}'
    top-bar: 'linear-gradient(90deg, {colors.brand-violet-1}, {colors.brand-teal-1} 55%, {colors.brand-coral-1})'
    value: '{typography.stat-value}'
    value-color: '{colors.text} for an unsigned figure; a signed figure takes {colors.positive}/{colors.danger} (the brand teal / coral) with its sign glyph; never the accent (rule C, 2026-11-03 — Colors → the number colours)'
    label: '{typography.stat-label}'
    min-height: 120px
    variants: 'lead (.stat--lead, 132px min, sub-line) and compact (.stat--compact, 96px min, 22px value) on the Wealth band since issue 797 — Components → KPI band'
    value-suffix: '<small class="value-suffix"> after the digits, {typography.stat-label} size, {colors.text-muted}, 4px gap; digits never wrap'
    sub-line: '.stat__sub — 12px/500 {colors.text-muted}, its figures 650 {colors.text}, signed ones in their sign colour'
  kpi-strip:
    frame: '1px solid {colors.border}, {rounded.lg}, {shadows.panel}; cells divided by 1px {colors.border}; two by two under 680px'
    cell: 'a link, 84px min, 14/16px padding; label {typography.stat-label}; value 20px/700 {colors.text} (signed: {colors.positive}/{colors.danger}); sub-line 12px {colors.text-muted}'
    stale-sub-line: '{colors.warning}, weight 600, :alert_triangle at 12px before the count; rendered only when the count is > 0'
    basis-line: 'view · period to date · currency · what the quotes cell measures'
    pending: 'label stays, value skeleton at the value footprint, aria-busy; the strip is absent in the empty state'
  phone-row:
    grid: 'auto minmax(0, 1fr) auto auto — logo, body, figures, kebab; 10px column gap; 10px block padding; 1px {colors.border} between rows'
    name: '{typography.table-cell} weight 600, wraps'
    identifiers: '12px {colors.text-muted}: ticker · ISIN · class badge (or the quick-assign control); date · kind over the subject on the history'
    figures: 'right-aligned tabular; the first at 14px/600, the second at 12px muted (the change, the stale marker, quantity × price)'
    states: 'is-selected paints {colors.selected}; is-retired dims like the table row; "no price" and "—" as words'
    shown: 'under 560px only — the table wrapper is display none there, the rows display none above'
  filter-sheet:
    control: '.filter-sheet-toggle — a pill (1px {colors.border}, 999px) with the filter glyph, the word Filter and the active-chip count as a badge; inline-flex under 560px, display none above'
    sheet: 'native <dialog> at the viewport bottom (the row menu mechanism): full width, 85vh max, 12/16px padding plus the safe-area inset, top corners {rounded.md}, the modal backdrop tints'
    families: 'stacked blocks headed by their names ({typography.stat-label} voice), chips wrapping; the builder in flow; Reset and Done at the foot'
    focus: 'the ModalDialog hook — showModal on open, Esc closes, focus returns to the control'
    surfaces: 'both list surfaces that carry a chip row — the securities toolbar (issue 800) and the transaction history (issue 816). The history sheet stacks the account, type and changed-since families and takes the demoted "More filters" conditions in with them, so the phone has ONE filter entry point; above 560px each page renders its own unchanged chip row and the control is hidden'
  bucket-list:
    scope: 'the index of a thing you own several of and open one of: the Views and Buckets lists, and the Classifications index (issue 808). Not a data table — a table is for comparing columns, a bucket-list is for choosing a row'
    row: 'a link element, not a row with a link in it: `__main` carrying `__name`, then `__rule` or `__usage` in {typography.control-label} voice at {colors.text-muted} under it, `__figures` in the trailing slot, and the kebab of the Tables pattern as the trailing action. The whole row is the target; the kebab is the only thing inside it that is not'
    figures: 'SHORT and tabular — the slot is `white-space: nowrap` and right-aligned. A user-supplied name never goes in it; a name belongs in `__main`, where it can wrap'
    empty: 'the .empty-state sentence, never a bare `<ul>` — a list that renders nothing looks broken rather than empty, and every other new list in the batch carries one'
  bucket-cell:
    chips: 'the assigned buckets as {components.chip}, the + control after them, a +N overflow chip past four; an empty set reads as the word "no bucket" in muted italic, never as a blank cell'
    overflow: 'a real <button> disclosure that expands the cell in place (issue 842, Sprint 14 pick E2-A, 2026-09-23; board ux-design-2026-09-20/02-bucket-overflow-chip). Two states: collapsed it reads "+N more" (DE "+N anzeigen") over the first four chips; expanded every assigned chip renders and it reads "Show fewer ▲" (DE "weniger"), the caret aria-hidden. aria-expanded as a string, the 2px accent focus ring, the 44px floor under pointer: coarse. It never opens the picker — the + control does. No meaning in the cell lives only in a title attribute: the overflow carries none, the scope sub-line replaced the "Both" micro-label, and a chip title only repeats that chip own visible name past its truncation'
    scope: 'a sub-line under the chips saying what the set applies to — depot and cash account, the depot, or the cash account — readable without interacting; it replaces the "Both" micro-label whose meaning lived in a title attribute (issue 806, variant A)'
    actions: 'row actions behind the kebab of the Tables pattern, never as a fourth control in the cell: "Tag separately" sits there'
    card: 'the accounts table becomes the phone''s card wherever its wrapper is narrower than 840px — a container query on the wrapper (`container: accounts / inline-size`, `@container accounts (width < 840px)`), not a viewport breakpoint, so the sidebar''s 220, 72 or 0 px never cuts the table. The bound: 618px of columns that do not depend on the data (Currency 80, the role with its ⓘ 155, Balance 121, Buckets 220, the kebab 42) and the Name column''s 13.5rem (216px) floor make 834px, and a seven-digit balance adds 4px. A longer name breaks inside its cell (`overflow-wrap: anywhere`), so no stored name moves the bound; the wrapper stays `overflow: visible`, so the bucket picker still escapes it, and in the table it opens leftward from its chip group''s end (`left: auto; right: 0`). The amount and "Set balance" never wrap (`white-space: nowrap`). Added 2026-10-31, issue 1145, pick N15 = A of board ux-design-2026-10-09/05-accounts'
    role: 'the Liquidity role select carries its label visually-hidden only where the table shows its head (`@container accounts (width >= 840px)`, the complement of the card''s query; above 640 px until 2026-10-31) — the column head states it once for the whole table; in the card the head is hidden too, so the label shows beside the select (`.liquidity-role-field__label`, {typography.control-label} size at 11px, weight 600, {colors.text-muted}) with the role''s ⓘ beside the word (amended 2026-10-07, issue 1085, board ux-design-2026-10-04/07-floor rule ⑦). The card names the bucket cell the same way: `.bucket-chip-group__label` opens each chip group with the head''s word "Buckets" and the Buckets ⓘ beside it, in the role label''s voice (11px, weight 600, {colors.text-muted}), shown only where the head is hidden (`display: none` beside it); the scope line keeps its sentence only (amended 2026-10-31, issue 1162, pick N16 = A of board ux-design-2026-10-09/05-accounts)'
    target-size: 'under @media (pointer: coarse) the chip''s × and + are {spacing.touch-target} squares, and a chip holding a × gives up its block and right padding so the × fills its end (46px on touch), its corners the pill''s end (0 left, {rounded.full} right) and no shadow at any width; the role select and "Set balance" take {spacing.touch-target} min-height, and the role field keeps {spacing.3} between label, ⓘ and select so the ⓘ''s touch ring stays off the select. On the desktop the + is the 22px circle it declares (`min-height: 0`), and the × is the same 22px, at the pill''s end, in a chip that gives up its block and right padding, so a chip holding one is no taller than one without (amended 2026-10-31, issue 1161, board ux-design-2026-10-09/05-accounts ③). Added 2026-10-07, issue 1085, rule ⑧, and the review of U5'
  security-metric-grid:
    placement: 'under the price chart on the securities detail chart tab, never on a tab of its own — a moving average means its distance to the price and its crossing with the other average, and separating the figures from the series makes both unreadable (issue 824, pick D1-A)'
    cells: 'the .overview-metrics grid of issue 804, reused rather than reinvented: a `<dl>` of `auto-fit` cells (two per row under 720px), each a {typography.stat-label} term over a {typography.stat-value} value, the distance or unit in the {components.value-slot} suffix, and the window plus the observation count as a {typography.control-label} sub-line at {colors.text-muted}. Six cells: SMA-50, SMA-200, volatility, maximum drawdown, momentum, the 52-week range. A signed value carries the sign colour the same grid carries on the Overview tab — two tabs of one pane may not disagree'
    series: 'SMA-50 and SMA-200 draw as the chart second and third series by default, their toggles unchanged so a reader can turn them off. Because they are on by default the chart carries a LEGEND naming every active overlay, each swatch drawn with that series own stroke class — the toggle pill tint is colour only and disappears under forced-colors, so it is not a mapping from a dashed line to a name. Amended 2026-12-12 (Sprint 40 S2, issue 1529; ADR-0047''s amendment of 2026-12-12, point 2): the toolbar''s pills MA30, MA50 and MA200 draw the engine''s average over the whole stored history (`SecurityMetrics.sma_series/3`), cut to the drawn closes, so every range from 1M to Max carries one point per drawn close wherever n closes stand before it, a history that starts inside the range starts its line on its n-th close, and the last point is the SMA cell''s figure. A window the stored history is too short for is drawn on no range: its `.chart-toggle` is not pressed (`aria-pressed="false"`), is `disabled` and gives the reason in its `title`, „Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“ (English "Not drawn: 200 closes needed, 120 closes stored."), as the percent pill states its lock in the privacy mode; the legend names no such line'
    period: 'ONE control: the chart own range buttons. The engine windows are fixed (30/90/365 days and 3/6/12 months), so a range snaps to the nearest at or below it and the cell NAMES that window in words — "90 days", "12 months" — beside the span it measured. A date range alone is not the disclosure: a reader who picked 6M would have to subtract two ISO dates to learn the figure is a 90-day one'
    refusal: 'a metric below its minimum reads "not computable" and still shows its observation count — the reader learns how far short the series falls, not that the figure is zero'
    basis: 'one line under the grid: the series, the currency, the gap rule, the annualization, and that the block reports rather than evaluates'
  security-events-tab:
    placement: 'the ninth tab of the detail pane — "Dates", de "Termine" (issue 828, pick D2-B); the Research tab keeps exactly what it has. The label follows the bilingual rule: the source string is English, the German translation is German, and a German word in the English UI needs the term-of-art carve-out, which a calendar tab does not have'
    rows: 'the .research-timeline shape of ADR-0044 reused, not a second list: an ordered list, newest relevant first, each entry a head / body / meta stack. The head carries the kind as a badge, the date said the way it is known (a day, a range, a month), the timing qualifier and the ADR-0044 source quality as words; the body is the note; the meta line is the source link and the last-checked day, joined by „ · “ and absent when neither is known (#1365). The timing qualifier and the confirmed marker are two different facts and neither label may contain the other — "Announced" is the date being set, "Took place" is it having happened (Sprint 13 closing act)'
  due-card:
    placement: 'the Overview attention column beside Off target and data quality (issue 828, pick D3-A) — no route, no sidebar entry, per ADR-0024'
    scope: 'the WHOLE CATALOG by default; a security with no position carries a "no position" badge and is kept, because filtering it away is the defect the object exists to prevent'
    rows: 'security, kind, the date and its timing qualifier, each row linking to that security Termine tab; absent entirely when nothing is due, never an empty card'
  booking-drawer:
    shape: '{components.panel} in the detail pane\'s dress (.detail-pane): 1px {colors.border}, {rounded.lg}, {shadows.md}, {spacing.3} padding; a head with the title and a close control'
    placement: 'a native <dialog> opened non-modally beside the history (grid minmax(0,1fr) minmax(320px, 380px)), sticky under the top bar; under 720px a modal bottom sheet (fixed, full width, 88vh max, the modal backdrop tints)'
    fields: 'stacked {components.native-control}s — type, date, the depot it books to, security — then quantity and price paired; costs and note behind one disclosure; the sell-lot preview beneath'
    foot: 'Record transaction as {components.button}.primary, Cancel as the ghost button'
    focus: 'the ModalDialog hook with data-sheet-below="720": show() or showModal() by width, Esc closes both, focus returns to the control'
  hero:
    composition: 'headline value + as-of basis line above the curve; €/% series toggle and period control on the chart toolbar row'
    value: '{typography.stat-value}'
    basis-line: '{typography.stat-label}'
    toggle: 'reuses {components.selected-segment}; aria-pressed state'
    curve: '{components.chart-frame}'
    period: '{components.period-control}'
  panel:
    background: 'color-mix(in srgb, {colors.bg-elevated} 94%, transparent)'
    border: '1px solid {colors.border}'
    radius: '{rounded.lg}'
    padding: '{spacing.panel-pad}'
  selected-nav:
    scope: 'sidebar navigation and first/second-level tabs'
    rule: 'UX-DR16 (mapping in EXPERIENCE.md), UX-DR18 for the reserved metrics'
    sidebar-active: 'background linear-gradient(90deg, {colors.accent-soft}, transparent 80%) — 80% is the gradient STOP POSITION, not an opacity; border-color color-mix(in srgb, {colors.accent} 26%, transparent); 6px marker dot filled {colors.accent} with box-shadow 0 0 0 3px color-mix(in srgb, {colors.accent} 18%, transparent) (app.css:410-414, 443-454)'
    tab-active: 'label in {colors.accent}, 2px {colors.accent} bottom border, weight 600'
    tab-rest: '{typography.control-label} in {colors.text-muted}, 2px transparent bottom border'
    icons: 'first-level tabs carry an icon + label; second-level tabs are the same control, smaller and iconless'
    target-size: 'BOUNDS ON "SMALLER" (UX-DR6, added 2026-08-05). Second-level tabs drop the icon and tighten the padding — nothing else. The label stays at {typography.control-label} (12px), and under @media (pointer: coarse) BOTH levels take {spacing.touch-target} min-height. "Smaller" never means below the floor. Today neither level has a coarse-pointer clause: .area-tab (app.css:4340-4346) declares no min-height at all and is padding-derived, so the first level fails the floor while the second-level .detail-pane-tab meets it (app.css:4603-4608) — inverted, and enumerated in EXPERIENCE.md → Alignment inventory → UX-DR6.'
    width-reserved: 'required — {components.width-reserve}, technique: invisible bold shadow text on the label'
  selected-segment:
    scope: 'toggles, filters, period selection — anything picking one of N adjacent options'
    rule: 'UX-DR16 (mapping in EXPERIENCE.md), UX-DR18 for the reserved metrics'
    group: 'inline-flex, 1px solid {colors.border}, radius {rounded.md}, background {colors.bg}. No overflow hidden (#875 review round, 2026-09-25): the clip cut the options'' outset focus ring off at the track''s edge, so an option next to the filled one showed no focus at all; the outer options round their own outer corners ({rounded.md} less the 1px border) and the active fill follows the track without it'
    option: 'min-height 30px, padding 4px 9px, {typography.control-label} in {colors.text-muted}, 1px {colors.border} divider, no radius except the outer corners of the first and last option, no shadow. The 30px is the DESKTOP density only; it is a third desktop step alongside {spacing.density-control} (34px) and is left unreconciled here — recorded as a follow-up, not solved opportunistically.'
    target-size: 'under @media (pointer: coarse) the option takes {spacing.touch-target} min-height with the label unchanged at 12px (UX-DR6, added 2026-08-05 — the definition previously wrote a 30px target and named no floor, which is what let the whole segmented family ship uncovered). This clause binds every call site the class absorbs: .segmented-control__option, .range-button, .chart-toggle, .period-buttons .button-mini, .view-chip. Only .view-chip has the clause today (app.css:4888-4891). Amended 2026-10-07 (issue 1062, board ux-design-2026-10-04/07-floor rule ② and found while drawing): .segmented-control__option, .range-button (44 × 44) and .chart-toggle carry it; .period-buttons .button-mini does not yet.'
    option-hover: 'background {colors.hover}, text {colors.text}'
    option-active: 'filled {colors.accent}, text {colors.on-accent}'
    option-focus: 'the solid 2px {colors.accent} outline at a 2px offset, clear of the option''s own fill; the focused option paints above its neighbours (position relative, z-index 1), and the track never clips the ring'
    width-reserved: 'required — {components.width-reserve}, technique: fixed track width — the group sizes to its widest option in its active appearance and does not resize when the selection moves'
  selected-row:
    scope: 'selection inside lists, tables and trees'
    rule: 'UX-DR16 (mapping in EXPERIENCE.md), UX-DR18 for the reserved metrics'
    background: '{colors.selected}'
    edge: 'inset 3px 0 0 {colors.accent} on the leading edge (LTR: left)'
    text: 'unchanged; the row label may take {colors.accent} but must not change weight'
    vs-hover: 'hover is {components.data-table}.hover — the SAME accent family at a lower strength and with NO edge. Selection is strictly stronger: hover = color-mix(in srgb, {colors.accent-soft} 42%, transparent); selected = {colors.accent-soft} at full strength (that is what {colors.selected} aliases). A diff that renders selection at the hover strength, or hover with an edge, is a review reject.'
    width-reserved: 'required — {components.width-reserve}, technique: permanently reserved ornament slot — every row in the list carries the 3px leading gutter, transparent when unselected'
  data-note:
    scope: 'anything the app tells the operator about their data'
    rule: 'UX-DR17 (defined in EXPERIENCE.md), UX-DR7 for the encoding'
    severities: 'note · attention · problem — exactly three, never a fourth'
    encoding: 'colour AND icon AND word, never colour alone (UX-DR7/UX-DR17)'
    note: 'border 1px {colors.border}, background {colors.bg-muted}, text {colors.text-muted} (5.21:1)'
    attention: 'border 1px {colors.warning}, background {colors.warning-soft}, text {colors.warning} (4.84:1 light, 8.45:1 dark)'
    problem: 'border 1px {colors.danger}, background {colors.danger-soft}, text {colors.danger} (5.39:1 light with the token darkened 2026-08-05, 6.46:1 dark over {colors.bg-dark} / 5.89:1 over {colors.bg-elevated-dark}). CLOSED 2026-08-05 — the gate that blocked this line is decided under Colors → the danger-tint gate; symmetric with attention, whose body text is likewise its own semantic hue on its own tint.'
    radius: '{rounded.md}'
    padding: '{spacing.2} {spacing.3}'
    semantics: 'the severity WORD is always in the DOM as text (.visually-hidden where the visual design shows only the glyph); the glyph is aria-hidden="true", so it is never announced and never announced twice. Colour is the third channel and the only droppable one (UX-DR7).'
    announcement: 'PER REGION, NEVER PER NOTE. A section that can render more than one note exposes ONE live region around the list; N notes must never produce N announcements. Politeness by severity: note and attention are role="status"; problem is role="alert" ONLY where the note appears in direct response to an action the operator just took (which is the {components.inline-result} case, and is why that component already says so). A problem present on first render, or arriving with a batch — the Wealth data-quality list, an import preview — is role="status" like the rest of its region: a data-quality section arriving with a dozen problems would otherwise fire a dozen assertive interruptions and drown the surface.'
    placement: 'inside the same `<section>` element as the data it describes, and before that section closes. The remedy control is a child of the note. A note whose data is in a different `<section>` is a violation; the ~1100px gap on Wealth data quality is the failing case.'
    icon: 'note → :asterisk · attention → :alert_triangle · problem → :alert_octagon (decided 2026-08-05, designer). All three are ADDITIONS to the app_shell.ex icon set — see Components → Data note'
  period-control:
    appearance: '{components.selected-segment}'
    tokens: '1M 3M 6M YTD 1Y 3Y 5Y Max — one vocabulary app-wide; each surface declares the subset it offers'
    custom-range: 'behind a disclosure ({components.disclosure}), never permanent chrome; its body is a popover on the trigger (issue 801, C5-A) — the heading and the chart do not move when it opens'
    date-fields: '{components.native-control} — ISO in the input; the applied range chip reads Format.date (amended 2026-10-07, Sprint 19 U3; it said "not only in the display")'
  disclosure:
    scope: 'data-as-table under every chart; custom range; entry forms out of the reading sightline'
    rule: 'UX-DR10 (defined in EXPERIENCE.md), UX-DR19 for the marker'
    control: 'quiet text summary — {typography.control-label} in {colors.text-muted}, pointer cursor'
    marker: 'defined chevron, never the raw browser triangle'
    action-summary: 'a disclosure that opens an action rather than data keeps the accent colour (the plan editor''s "Rename" and "Positions (n)", issue 873 and F2-A); the marker and the size are the class''s'
    purpose-line: 'exactly one sentence, ≤ 90 characters in the source (English) msgid, of the form "<what the table holds> — <why it is here>". Example shape: "Every plotted point as a row — the chart data without the chart." No second sentence, no link. Over 90 characters is a review reject; the bound is what makes UX-DR10 verifiable on a diff.'
    label: '"Data as table" — one wording app-wide (decided 2026-08-05, designer; de: "Daten als Tabelle"). Copy rule in EXPERIENCE.md Voice and Tone'
    body: '{components.data-table} for the data-as-table case'
  value-slot:
    scope: 'every rendered money, percentage or quantity that can be absent'
    rule: 'UX-DR20 (defined in EXPERIENCE.md)'
    metrics: 'the slot reserves its final footprint in all four states; no state may reflow its neighbours'
    numerals: 'tabular-nums in every state, including mid-count'
    final: '{typography.stat-value} or {typography.table-cell}, full colour'
    pending: 'last known value at {colors.text-muted} plus {components.recomputing-cue} on the line beneath it; where no prior value exists, {components.value-slot}.pending-fallback. The colour step is the WEAKEST of the three channels and never the only one — see .state-exposure and .stale-marker, which are binding (UX-DR7).'
    state-exposure: 'the slot element carries aria-busy="true" for the whole of pending AND settling and aria-busy="false" from the moment the final value is assigned. The slot is never inside an aria-live region and is never aria-hidden (announcement policy: EXPERIENCE.md → State Patterns, the recomputing cue, item 4).'
    stale-marker: 'REAL DOM TEXT inside the slot and BEFORE the digits in document order, so a linear read reaches the qualifier before the number — source shape "Last known value —", .visually-hidden (app.css:225-232) where the visual design already shows {components.recomputing-cue} beneath. Never a ::before content string, never a title attribute, never carried by the colour step. Without it a screen reader, a braille line and a forced-colors user all receive a plain authoritative number that is not the current one, which is worse than the bare … it replaces.'
    forced-colors: 'under forced-colors: active the {colors.text-muted} step collapses into {colors.text} and the state is carried entirely by .stale-marker and {components.recomputing-cue} (text plus a border-drawn ring). PENDING must survive; SETTLING need not — a settling value is already final, so losing its distinction costs nothing, while losing pending asserts a stale figure as current. Stated as a ruling so the two are not treated alike.'
    pending-fallback: 'substance and dressing, and the substance is never gated. SUBSTANCE (always rendered, in every motion preference): a static {colors.text-muted} placeholder occupying the value footprint, plus .state-exposure and {components.recomputing-cue} carrying the word "computing" and no as-of date, because there is none. DRESSING (gated behind prefers-reduced-motion: no-preference): the skeleton gradient reusing .section-skeleton stops at text size, shimmering over that placeholder. Under `reduce` the shimmer is absent and the placeholder plus the cue remain — an indicator is replaced under `reduce`, never removed (Accessibility Floor).'
    settling: 'digits at {colors.text-muted}, a 2px accent bar beneath growing 0 to full width over the count; on settle digits snap to full colour and the bar fades. Under prefers-reduced-motion: reduce the settling state does not occur at all — the final value renders at full colour immediately, with no bar and no dimming (stated identically in EXPERIENCE.md → State Patterns).'
    not-computable: 'em dash, {colors.text-muted}, NOT at value weight — the state a stable input can rest in, so it must not look like a state in flight'
  recomputing-cue:
    scope: 'the operative element of the pending state — the thing that says a shown value is not the current one'
    anatomy: 'one line directly under the value, inside the reserved slot footprint: a ring glyph, then the as-of basis, then the recomputing word. Source shape — "<ring> Last known <as-of date> · recomputing".'
    glyph: 'the shipped .spinner ring (app.css:4706-4716) — 0.8em square, 2px currentColor border, transparent top segment, margin-right 0.4em, vertical-align -0.1em. NOT a new icon-set entry, so this cue does not wait on the icon-set story that the three severity glyphs and the clock glyph ride.'
    typography: '{typography.stat-label} size on stat cards, {typography.table-cell} in tables; colour {colors.text-muted} in both'
    word: 'the word is mandatory and carries the meaning on its own — "recomputing" (de "wird neu berechnet"), or "computing" (de "wird berechnet") in {components.value-slot}.pending-fallback where no prior value exists. Glyph plus word plus muted colour is three channels; UX-DR7 is satisfied without the animation and without the colour.'
    semantics: 'the whole cue is real DOM text and is never aria-hidden — it is the sentence that makes the dimmed number honest. The ring glyph is drawn with a border, not a character, so it needs no aria-hidden and it survives forced-colors: active. The cue never announces on its own: the slot is outside every aria-live region, and one polite region per surface announces the transition (EXPERIENCE.md → State Patterns, item 4).'
    reduced-motion: 'under `reduce` the ring stops and renders as a complete ring at 0.5 opacity (app.css:4724-4730); the word and the as-of date are unchanged. Nothing is removed — loading indication is information, not polish.'
    not: 'never the ⓘ character — ⓘ is the metric-DEFINITION affordance at eight call sites (UX-DR11). Never :refresh_cw either: that glyph already means "sync prices now" at three call sites (securities_live.ex:178, row_context_menu.ex:52 and :102), and a second meaning is banned.'
    provenance: '.working/loading-affordances.html, option P2 — the cue is rendered there and was part of what the owner picked; it never reached the spines until now'
  width-reserve:
    rule: 'a control whose active state changes weight, adds an icon or adds an ornament reserves that space in its rest state. UX-DR18 (defined in EXPERIENCE.md).'
    technique-by-class: 'ONE mechanism per selected-state class, not a menu — {components.selected-nav} uses invisible bold shadow text on the label; {components.selected-segment} uses a fixed track width sized to the widest option in its active appearance; {components.selected-row} uses a permanently reserved 3px leading ornament gutter, transparent when unselected.'
    tolerance: '0px — no measurable shift when selection moves'
  native-control:
    scope: 'date inputs, selects, <details> summaries, checkboxes, radios'
    rule: 'UX-DR19 (defined in EXPERIENCE.md)'
    container: 'inherits {components.input}'
    indicator: 'defined appearance — select chevron, disclosure chevron, checkbox mark — never the browser default'
    dates: 'ISO (YYYY-MM-DD) in the input; a displayed date follows the page language through Format.date — DD.MM.YYYY in German, ISO in English (UX-DR19 as amended 2026-10-03; amended here 2026-10-07, Sprint 19 U3)'
    checkbox: '14px box, accent-color {colors.accent}, label on the same line as the box'
  button:
    background: '{colors.bg-elevated}'
    border: '1px solid {colors.border}'
    radius: '{rounded.md}'
    min-height: 34px
    focus: 'the solid 2px {colors.accent} outline at a 2px offset on :focus-visible, one rule for .button, .button-primary, .button-ghost, .button-danger and .button-secondary; the ring sits outside the fill, and hover stays the fill change (2026-10-07, issue 1062, board ux-design-2026-10-04/07-floor rule ③)'
  input:
    background: '{colors.bg-elevated}'
    border: '1px solid {colors.border}'
    radius: '{rounded.md}'
    min-height: 34px
    focus: 'solid 2px accent outline (the indicator) + optional 3px accent ring at 18% (decoration only)'
  data-table:
    head: '{typography.table-head} on {colors.bg-muted}'
    cell: '{typography.table-cell}, tabular numerals in numeric columns, numeric columns right-aligned'
    hover: 'background color-mix(in srgb, {colors.accent-soft} 42%, transparent) — as built, app.css:1112-1114. Strictly weaker than {components.selected-row} and never carries the leading edge.'
    selected: '{components.selected-row}'
    scroller: 'own overflow-x container — required, UX-DR15, see Layout & Spacing'
  chart-frame:
    background: '{colors.bg} — as built, `.chart-frame` paints `--color-bg` in both themes (issue 1200)'
    border: '1px solid {colors.border}'
    radius: '{rounded.md}'
    aspect-ratio: '3 / 1'
    line: 'accent, 1.6px stroke'
    area-fill: 'fill {colors.accent} with fill-opacity 0.14 (app.css:3115-3117)'
    data-as-table: '{components.disclosure} — mandatory on every chart surface (UX-DR10)'
  chart-tooltip:
    scope: 'the crosshair readout on every chart surface — one tooltip, driven by the ChartCrosshair hook'
    font: '{typography.mono-data}'
    background: '{colors.bg}'
    border: '1px solid {colors.border}'
    radius: '{rounded.sm}'
  needs-attention-card:
    scope: 'the Overview block that answers "does anything need me?" (UX-DR2)'
    container: '{components.panel} as a workspace section; heading on the {typography.section-title} step'
    basis-line: 'directly under the heading, {typography.stat-label} in {colors.text-muted}: the view, the plan, and the threshold the count is computed against. Where the allocation carries several plans the line names that fact instead of a plan. Built today as the threshold clause alone (dashboard_live.ex, data-role="attention-explainer") — view and plan are the missing half.'
    item-row: 'a full-width link row: category name at {typography.body} in {colors.text}, then the drift figure right-aligned in tabular numerals. The figure is signed money semantics — {colors.positive}/{colors.danger} plus the direction word, never the accent (UX-DR7).'
    focus: 'the row (`.attention-item`) draws the shared 2px {colors.accent} outline at a 2px offset with {rounded.sm} corners under :focus-visible, never the browser ring; hover stays the underlined name. The same rule serves "Abgeschlossene Trades" and "Fällig" (Sprint 18 U4, H6.3, issue 1033).'
    severity: 'items do NOT each become a {components.data-note}. The card IS one attention-severity surface; its heading carries the severity, the rows carry the facts. A row that needs its own severity is a data-quality finding and belongs in the data-quality line instead.'
    cap: 'at most five rows (dashboard_live.ex @max_alerts); no "show all" affordance — the surface that owns the full list is Wealth → Allocation & targets, which every row links to'
    empty: 'one line at {typography.body} in {colors.text-muted} stating the condition is clear. No badge, no icon, no colour — an all-clear is not a finding.'
  data-quality-line:
    scope: 'the Overview data-quality block (UX-DR2, UX-DR17). Not the Wealth data-quality section, which is {components.data-note} rows.'
    form: 'ONE line, not a card grid. Rendered only when N > 0; absent entirely when N = 0, with no green all-clear badge. Decided 2026-07-12, recorded here 2026-08-05 — see Components → Data quality.'
    anatomy: 'a single {components.data-note} at the highest severity present, its word and glyph first, the count and the condition as the sentence, the remedy as a link inside the note'
    target: 'the link lands on the securities list ALREADY FILTERED to the offending set — not the unfiltered index. Blocked: securities_live.ex handle_params reads only `tab` and `id`, so no URL-addressable filter state exists yet.'
  inline-result:
    scope: 'feedback for an action the operator triggered — the replacement for .status-toast (issue #566)'
    placement: 'in the flow, immediately after the control that triggered the action, inside the same `<section>`. Never a floating overlay, never a corner. A result that has no trigger on screen is not an inline result — it is a page-level {components.data-note}.'
    appearance: 'reuses {components.data-note} severities verbatim: success reads as note, a recoverable failure as attention, a refused write as problem. No fourth appearance and no success-specific colour.'
    busy: 'while the action runs, the trigger carries the busy state and the slot reserves the result footprint, so nothing reflows when the result lands'
    persistence: 'persists until the next action on the same control, a navigation, or an explicit dismiss. It does NOT self-dismiss on a timer — the 4.5s auto-dismiss of .status-toast (AutoDismissToast hook) is exactly the behaviour #566 retires.'
    aria: 'the result region is `role="status"` (polite) for note and attention, `role="alert"` for problem; the region exists in the DOM before the action so the announcement is not lost'
    page-slot: 'a page that answers an action at its top — the transaction history, Accounts & depots, Buckets, Classifications, and Risk''s rule section — answers through this component, never through `.alert-success` / `.alert-error`: a success is a note, a refusal a problem (2026-10-07, issue 1064, pick J7 = A of board ux-design-2026-10-04/07-floor). Under coral in the dark theme the two alerts were pixel-identical and carried no word. The slot takes `.inline-result--page`, which keeps the alert''s footprint: the side gutter, 12px above a result, nothing at rest'
    dismiss: 'the × (`.inline-result__dismiss`) sits on the sentence line: 1.4rem wide, 1rem high, no 34px button floor, so a one-line result is one line (36px) with its severity word beside the sentence; under `pointer: coarse` 44 × 44 with 14px block padding given back as a negative block margin, so the target is 44px and the line stays 18px (Sprint 18 U4, H6.4, issue 1033)'
    dismiss-focus: 'the × draws the button family''s ring on `:focus-visible` (2px solid {colors.accent}, 2px offset; issue 1062 rule ③), not the browser''s `auto 1px`. After a dismiss the focus goes to the result''s trigger — the control the page names (`focus_return`), else the one that had the focus when the result arrived, else the one last activated; a control activated while a result is on show becomes the trigger at once, since an answer with the same text patches nothing (the γ closing act, G1) — while it is on the page and visible; else the section''s heading (`focus_fallback`: `tabindex="-1"`, `.result-focus-fallback`, which stops below the sticky top bar and draws the house ring with {rounded.sm} corners); a page without a section heading falls back to its toolbar''s first control. The headings that take it: Accounts'' "Depots and cash accounts", Snapshots'' list, the transaction history, Buckets'' "Views", Risk''s "Own rules", a classification''s name and "Create classification", the import preview; Securities falls back to its search field, the Quotes tab to its tab. Only the ×''s own removal moves the focus; a result arriving never does (2026-10-31, issue 1166, Sprint 21 board ux-design-2026-10-09/08-shared-copy, pick N13 = A; the `InlineResult` hook)'
  budget-meter:
    scope: 'the Tax allowance-order "fill level" — the only meter in the product'
    track: 'full-width bar, height {spacing.2}, radius {rounded.full}, background {colors.bg-muted}, 1px {colors.border}'
    fill: 'left-anchored, radius {rounded.full}, background {colors.accent} — the accent, because consumed allowance is neither gain nor loss'
    threshold: 'NONE. The fill does not change colour near the limit. Utilisation is not a severity: a fully used allowance is the normal end state of a tax year, not a warning. Anything genuinely wrong about the budget — a stale as-of date, a missing statement — is a {components.data-note} beside the meter, which is where the severity vocabulary already lives. This is a ruling, not an omission; it is why no UX-DR7 companion (a sign, a glyph, a word beside the colour) is needed here.'
    label: 'remaining amount at {typography.stat-value}, the as-of date on the basis line beneath at {typography.stat-label} in {colors.text-muted}'
    aria: 'role="meter" is not used — the pair renders as text plus a decorative bar, and the text is the accessible value'
  connection-state:
    scope: 'the LiveView socket — the characteristic degradation of a server-rendered architecture'
    placement: 'one band directly under the top bar, full workspace width, above the page content. Never a modal, never a toast: it is a persistent condition, not an event.'
    reconnecting: '{components.data-note} at attention severity, word plus glyph plus tone. The page keeps its last rendered content at full colour — NOT dimmed, because dimming means pending, and a dropped socket is not a computation in flight. Interactive controls stay enabled and simply do nothing; disabling them would be a second, competing way to say "unavailable".'
    disconnected: 'the same band escalated to problem severity once the client has stopped retrying, carrying a reload control inside the note'
    restored: 'the band is removed. No success confirmation — a restored connection is the normal state, and {components.inline-result} is for actions, not for conditions.'
    vs-pending: 'the distinction is load-bearing under the chosen pending treatment: pending dims the value and shows {components.recomputing-cue} per slot; a lost socket colours nothing and shows one band for the whole page. A reader must never have to infer which one they are looking at.'
    status: 'NOT BUILT and nothing is styled for it — app.css contains no .phx-loading, .phx-error, .phx-client-error or .phx-server-error rule, and layout_view.ex renders no #client-error / #server-error element. LiveView 1.2.8 already applies those classes to the LV root, so this is a stylesheet plus one band, not a mechanism.'
  chip:
    scope: 'the one chip — a filled tag naming a bucket, a status or a kind'
    shape: 'radius {rounded.sm}, padding {spacing.1} {spacing.2}, {typography.control-label}'
    fill: 'background {colors.bg-muted}, text {colors.text-muted}, no border. The accent-filled variant is reserved for {components.selected-segment}; a chip is never a control.'
    not: 'the outline chip and the grey initial-avatar square are not chips. The avatar is a logo placeholder (.security-logo--initial) and keeps its own name.'
  pill:
    scope: 'marker shapes only — locale pills, nav marker dots, splitter handles. Never an interactive control (see Shapes).'
    radius: '{rounded.full}'
    font: '9.5px, weight 700, uppercase, 0.06em tracking'
---

# Portfolixir — DESIGN.md

> The living visual spec (ADR-0038). Tokens are extracted from `priv/static/app.css` — the only stylesheet; hand-written, no Tailwind, no bundler. This document says how Portfolixir looks; `EXPERIENCE.md` says how it works. Where a rule in this file and the built UI disagree, the file is the target and the build carries the defect; every such disagreement is named below rather than quietly absorbed.
>
> Refreshed 2026-08-05 against the live-surface survey and the design critique of the 2026-08-01 UAT screenshots (`.decision-log.md`, session 2026-08-05).
>
> **Closing pass, 2026-08-05 (same session).** The owner delegated these calls to the designer, so each is marked **decided 2026-08-05 (designer)** where it lands, and each states the evidence it was derived from — measured ratio, token idiom, or code reference. Closed here: the computed contrast table (carried in verbatim), the two unmeasured pairings, `warning-soft-dark`, the three data-note glyphs, the funnel collision, and the disclosure label. Two of the closures are contrast **failures found while measuring** — white on the dark accent fills, and the missing dark warning tint — and are recorded as live defects under Violations, not as spec gaps.
>
> **Status: final (2026-08-05).** Every design question this session opened is decided. The three items below are **downstream work with owners, not open design decisions** — one is a decision gate of its own because it touches user-set data, two are implementation follow-ups. A design-critic review runs against this file as it stands and holds work to everything in it; the three below are out of scope for such a review until their own work lands.
>
> **Accessibility pass, 2026-08-05 (same day, after `review-accessibility-2026-08-05.md`).** The loading vocabulary this refresh introduced was specified in visual terms only, so pending, settling and the three severities had appearance and no programmatic contract. Closed here: the value slot's staleness contract ({components.value-slot}`.state-exposure` / `.stale-marker` / `.forced-colors`), the reduced-motion form of both the settling state and the no-prior-value fallback, the data note's assistive-technology contract, the coarse-pointer floor on the segmented and tab families, the recounted focus-suppression census, **and the danger-tint gate, which is decided rather than carried forward** — {colors.danger} is darkened to `#b91c1c` in light mode. Three sentences that described unbuilt behaviour as shipped are rewritten to state the requirement and name the gap (issues #645, #646, #647).
>
> | Open item | Where | What closes it |
> |---|---|---|
> | Category and series colour is unreconciled | Colors → Category and series colour | A ruling on the operator's palette freedom and on what the app does with a category colour below 3:1. Touches user-set data, so it is its own decision gate. |
> | The `px` / `rem` unit of record | Typography → Residual gaps | A lint rule or an agreed review convention. |
> | The icon-set additions are described, not drawn | Components → Data note | Path data for `:asterisk`, `:alert_triangle`, `:alert_octagon` and the stale-data clock, in `app_shell.ex` `icon_paths/1`. Does **not** block {components.recomputing-cue}, which deliberately adds no glyph. |
>
> Everything else in this file is binding, including the parts that describe defects: where the file and the build disagree, the build carries the defect.
>
> **Citation convention (2026-08-05).** Cite by the most stable handle available — a selector, a `data-role`, an element id, a function name — and add a line number only where nothing stabler exists. Line numbers drift with the next edit and turn a reviewer instruction silently wrong; several in the 2026-08-05 draft already had (`.workspace-page { overflow-x: clip }` was cited at 3934 and is at 3935; the plural-bug call sites were cited four lines off and one short). Existing line-number citations are kept where they are the only handle, and are re-verified when the section around them is edited.
>
> **On splitting the defect register out.** The rubric review proposed moving the per-line defect register — Violations, the Motion live-defect note, the Typography residual gaps, and the inline defect notes in EXPERIENCE.md — into a dated companion (`drift-register-2026-08-05.md`) that alignment stories close out. **Not done, and the reason is on the record rather than left implicit:** the register is what makes the rules holdable right now, and this session's evidence is that facts kept outside the two spines do not survive — the 2026-07-12 data-quality decision, the I2 income pick and the P2 cue anatomy all lived in a log or a working file and all three were lost. A third file is a third place to lose something. The register stays here; the citation convention above is the mitigation, and the Alignment inventory in EXPERIENCE.md is the part a story consumes. Revisit if the register outgrows the rules it serves.

## Brand & Style

Portfolixir is a self-hosted instrument for one operator. The surface reads like a quiet professional terminal: a 13px information-dense base, tabular numerals for money, monospace for chart data, soft elevated panels on a faintly accent-tinted canvas. It is unmistakably a tool — but a warm one: the body background carries a radial accent glow in the top-left corner, the sidebar has a subtle sheen, and the brand expresses itself through **one switchable accent color at a time**, derived from the three-color logo gradient (violet → teal → coral).

The accent system is the identity anchor (owner-loved, binding): the operator picks violet, teal, or coral in the top bar, and the entire surface — active nav, chart lines, focus rings, stat values, selected rows — re-keys to that choice. Dark and light mode both exist and stay; dark is not an afterthought but a full token set.

**The posture this refresh adds: one job, one solution.** The system is coherent at token level and incoherent at component level — the critique found every recurring UI job solved two to five times independently (five ways to say "selected", four ways to say something about the data, three ways to show a metric, three ways to render an empty value). Token fidelity is not design coherence. From here, a recurring job gets exactly one named component in this document, and a second treatment for the same job is a review reject, not a variant.

[ASSUMPTION] The existing token set is treated as closed; no new hues are introduced beyond the tokens above. Drift is corrected toward the tokens, never by adding one.

## Colors *(carries UX-DR8 — contrast commitments per surface, both themes; summarised in EXPERIENCE.md's rule index)*

- **The three accent variants** — {colors.accent-violet} / {colors.accent-teal} / {colors.accent-coral} (light), {colors.accent-violet-dark} / {colors.accent-teal-dark} / {colors.accent-coral-dark} (dark) — are mutually exclusive. `--color-accent` resolves to exactly one of them via `[data-accent]`; violet is the default. Each has a `-soft` companion used for selected rows, active-nav washes, and notes. The accent means "interactive / current / yours" — it colors the chart line, the active nav marker, links, tabs, chips, the primary button and focus outlines. **It marks controls only, never a figure** (rule C below, 2026-11-03); until then it also coloured unsigned stat numbers.
- **The brand gradient stops** ({colors.brand-violet-1} → {colors.brand-teal-1} → {colors.brand-coral-1}) appear *together* in exactly one place: the 3px top bar of `.stat` cards. They are the only moment all three logo colors coexist; keep it that rare.
- **Semantic colors** are accent-independent: {colors.positive} for gains, {colors.danger} for losses and destructive actions, {colors.warning} for caution states, {colors.tx-buy} / {colors.tx-sell} for transaction markers on charts. **Gain/loss color never re-keys with the accent — money semantics outrank brand.**
- **The number colours — rule C** *(2026-11-03, Sprint 23 C2, plan D-11; board `mockups/ux-design-2026-11-02-sprint23/04-number-colours`, pick Q7 C, adopted on the planning PR)*. **One green and one red:** {colors.positive} and {colors.danger} are aliases of the brand teal and coral — `var(--color-accent-teal)` / `var(--color-accent-coral)` in all four theme blocks of `app.css`, light `#0f766e` / `#ce1b42`, dark `#2dd4bf` / `#fb7185` — so a gain, a buy marker and a success mark share one green, and a loss, a problem note and a destructive control share one red, whatever accent is set; {colors.danger-soft} stays. **An unsigned figure takes {colors.text}**, never the accent (the stat card's `value-color`, the Overview's KPI strip, the summary line); **a signed figure** takes the teal or the coral, and its sign stays a glyph ("+9,0%", "-975,15"), so colour is never the only carrier. *Why:* the owner's report of 2026-11-02 — under the teal accent Wealth's unsigned KPI value was teal (`#0f766e`) beside emerald gains (`#047857`), two greens, and under coral a coral total sat beside a red loss. The clash came from figures taking the accent, not from the gain colour, so neither recolouring the gains (board 04's A) nor painting every figure in the accent (B, which drops the one colour that tells a gain from a loss at a glance and makes every figure look like a control) fixed it. *The cost:* under the teal accent a teal control (the active tab, a link, the primary button) can sit beside a teal gain, and under coral a coral control beside a loss; the collision moves from figure against figure to control against figure, and a control is told apart by its shape. Every pair clears 4.5:1 (the computed table, the 2026-11-03 recomputation). `CssNumberColoursTest` holds the aliases and the rule that no figure selector takes the accent.
- **Semantic color applies wherever a sign exists**, at every level of a table — data rows, subtotals and totals alike. A negative row and a negative total are the same fact at different granularity and must look like it. *Amended 2026-10-31 (Sprint 21 γ3, issue 1147, pick N10 A):* the sign meant is a gain or a loss; a flow's sign is a direction and stays uncoloured (the contribution table, the transaction history).
- **A figure that reads zero carries no sign and no gain/loss colour, wherever it is printed** *(amended 2026-10-31, Sprint 21 γ4, issue 1149; board `mockups/ux-design-2026-10-09/04-wealth-income` ③, before/after)*. The Trades amendment's rule (2026-10-07, "a figure's sign and its colour are decided on the figure as displayed") is general: `Format.money/2` and `Format.percent/2` print a value that rounds to zero without a sign from either side ("0,00", "0,0", never "-0,00" or "-0,0"), as the signed forms already did, and every sign class takes the displayed sign (`Format.displayed_sign/2`, `Format.displayed_percent_sign/1`) — Wealth's badge and KPI cards, the contribution table, the Overview's card, strip and trades card, and a security's Overview and Holdings tabs; and, since the review of the γ4 build, the snapshot comparison, the sell preview, the securities list's signed cells, the Risk tab's maximum drawdown and the allocation's drift cells. Inside a stat card a figure that reads zero takes `is-flat` (body ink), as Wealth's cards do, never no class: the card's `.stat strong` gave it the accent (the snapshot comparison's returns, Risk's maximum drawdown; the γ closing act, DB1) — since rule C (2026-11-03) it is body ink either way, and the class still states that the figure is directionless. The contribution table's drift bar is drawn only where its figure does not read zero. A day change of +0,004 % reads "0,0%" (the one-decimal form issue 1201 gave the security pages) and an unrealised −0,004 EUR "0,00", both in body ink.
- **{colors.logo-plate} is constant white in every theme** by design (issue 449): the plate behind real image logos does not follow the theme. **{colors.on-accent} no longer is** — amended 2026-08-05 (designer): white on the three dark accent fills measures 1.86–2.72:1, so the token is light `#ffffff` / dark {colors.on-accent-dark}. See the computed table below.
- **Surfaces** layer tonally: {colors.bg} canvas → {colors.bg-elevated} panels/inputs → {colors.bg-muted} table heads and wells. The sidebar has its own near-white violet-tinted surface ({colors.sidebar}) with a gradient sheen. Dark mode mirrors the whole stack on a blue-black ramp ({colors.bg-dark} → {colors.bg-elevated-dark} → {colors.bg-muted-dark}).
- **Text** has four steps, two of which may carry content: {colors.text} (primary) and {colors.text-muted} (secondary — the floor for anything readable). {colors.text-subtle} is for **disabled states and pure decoration only** — at 2.47:1 in light mode it must never convey content; readable tertiary content uses {colors.text-muted}. {colors.text-soft} is a violet-leaning decorative step, never body copy (3.48:1 light).

**Theme mechanism (as built):** `prefers-color-scheme` media queries provide system-follow defaults; explicit `[data-theme="light"|"dark"]` attributes override them, and must win in both directions. The top bar exposes a three-state theme menu (system / light / dark) and the accent menu (violet / teal / coral). Both are progressive-enhancement controls (CSS `<details>` + small hooks), no bundler involved.

**Contrast commitments (binding):**

- Normal-size text ≥ 4.5:1 on its surface in both modes — satisfied by {colors.text} and {colors.text-muted} only; the other text steps are barred from content (above).
- Accent as text: **all three accents pass at body size in both modes**, on every surface a link or an accent word sits on — the canvas, panels, muted wells, the accent's own tint and the attention and problem notes (computed table below). Until Sprint 18 coral passed only as large text in light mode (`#e11d48`, 4.38:1 on the canvas) while the build used it as body-size link text everywhere; issue 908 (pick H5) moved {colors.accent-coral} to `#ce1b42`, and the closest row is now coral on its own tint and on {colors.danger-soft} at 4.53:1.
- Semantic colors ({colors.positive} / {colors.danger} / {colors.warning}) pass ≥ 4.5:1 on all standard surfaces in both modes — including {colors.warning} on {colors.warning-soft} (4.84:1 light, 8.45:1 dark once the dark tint exists).
- **A label on an accent fill is normal text and takes the 4.5:1 bar** — it is not an "indicator" exempt at 3:1. This is why {colors.on-accent} is theme-dependent (added 2026-08-05).
- Meaningful graphics (chart lines, buy/sell markers) ≥ 3:1 against {colors.bg}, the colour `.chart-frame` paints in both themes (issue 1200).
- **The settling bar is a meaningful graphic** and takes the same 3:1 floor, against {colors.bg-elevated} in both themes — it is the only carrier of "this number is still moving" for a user who cannot perceive the digit colour step. It also carries a **minimum rendered length of 8px**: a bar that starts at zero width is invisible for the first frames of a 600ms count, which is exactly when the not-final signal matters most. The bar grows from that minimum to full slot width, not from nothing (added 2026-08-05, closing the last accessibility finding).
- Focus indicator: solid 2px accent outline ≥ 3:1 against adjacent colors; the 18%-opacity soft ring is decoration, never the indicator (see EXPERIENCE Accessibility Floor).
- **A state distinction must survive `forced-colors: active` (binding, added 2026-08-05).** Under forced colors the author palette is replaced by a small system palette: {colors.text-muted} and {colors.text} collapse to one value, tints are dropped, and a thin bar drawn as a background disappears into the canvas. Any state whose only carrier is a colour step therefore ceases to exist for that reader — which is the pending state's failure arriving through a second door. Every distinction the design depends on is carried by text, a glyph, or a border, and the colour step is the reinforcement. `app.css` contains **zero** `forced-colors` rules today; the behavioural rule is in EXPERIENCE Accessibility Floor and the per-state carriers are in {components.value-slot} and {components.data-note}.
- 9px chart-axis type is tolerated only because every chart's data is also reachable as a table (EXPERIENCE Accessibility Floor, binding).

### Category and series colour

Two colour systems exist that the token set above does not cover, and pretending otherwise is what let them drift.

**Category colour is user-set and outside the token system.** A classification category carries a `color` the operator picks freely — the schema validates only `~r/^#[0-9a-fA-F]{6}$/` (`category.ex:15`) — and that hex is written as an inline style into the sunburst segments, the legend swatches, the drift-table swatches and the tree row swatches (`portfolio_live.ex:1027` and the `.sunburst-seg` fill, `classifications_live.ex:387`). No token mediates it, no contrast is checked, and the closed-token-set assumption above does not apply to it.

Three positions on this coexist in the project and **cannot all be true**: the closed token set stated here; the build's free-form per-category hex; and the 2026-08-05 decision that stacked income segments come from tints of the active accent. Reconciling them touches user-set data, not just styling, so it is **a decision gate of its own and is not settled here** (also recorded in EXPERIENCE.md → Per-instrument income). What would close it: a ruling on whether the operator picks freely from a constrained palette, and whether the app corrects, warns about, or ignores a category colour that fails contrast.

What binds today, regardless of that gate:

- A category swatch is a **meaningful graphic** and takes the 3:1 floor against {colors.bg}, the chart frame's colour — the same commitment the buy/sell markers take. A swatch below it must not be the only channel distinguishing two segments.
- Category colour never carries a fact colour already owns. Over/underweight, gain/loss and severity stay on {colors.positive} / {colors.danger} / {colors.warning}, on top of whatever hue the category has.
- **Series colour** (multi-series charts: the two snapshot polylines, stacked income segments) is not category colour. Series are separated by **direct labelling first**, and colour second — which is the constraint that caps stacked income segments at three plus a remainder (EXPERIENCE.md).

### The danger-tint gate *(found 2026-08-05 while closing the data-note component; **DECIDED 2026-08-05**, same day)*

{components.data-note}.problem is specified as {colors.danger} text on a danger tint. **It was not buildable at 4.5:1 with `#dc2626`, and the failure is live in the build today.**

`.alert-error` (app.css:1167-1171) renders `color: var(--color-danger)` on `background: var(--color-accent-coral-soft)` — the values now named {colors.danger-soft} / {colors.danger-soft-dark}. Measured with the same method as the tables above:

| Pair | Ratio | Verdict |
|---|---|---|
| danger #dc2626 / danger-soft #ffe4e6 | **4.02** | **fail normal text** (pass 3:1 as graphic) |
| danger #dc2626 / bg-elevated #ffffff | 4.83 | pass — but only 0.33 of headroom |
| danger #dc2626 / bg #f6f7fa | 4.51 | pass, at the threshold |
| danger #dc2626 / bg-muted #eef1f6 | **4.27** | **fail normal text** — measured 2026-08-05, previously unrecorded |
| text #0e141b / danger-soft #ffe4e6 | 15.42 | pass |
| text-muted #5a6577 / danger-soft #ffe4e6 | 4.91 | pass |
| danger-dark #fb7185 / danger-soft-dark composite #2d111c over bg-dark | 6.46 | pass |
| danger-dark #fb7185 / danger-soft-dark composite #341a29 over bg-elevated-dark | 5.89 | pass |

The dark half is fine. The light half is not, and no tint of the danger hue rescues it: {colors.danger} clears 4.5:1 on plain white by 0.33, so **any** tint that darkens the ground at all drops it below the bar — measured at 6%, 8%, 10%, 12% and 16% of {colors.danger} over {colors.bg-elevated}, the ratio runs 4.41 → 4.28 → 4.13 → 4.01 → 3.75.

Three resolutions existed and each cost something:

1. **Darken {colors.danger} for light mode.** Fixes it everywhere at once, and re-opens every row of the contrast table that cites `#dc2626`.
2. **Problem-severity body text becomes {colors.text} on {colors.danger-soft}** (15.42:1), with {colors.danger} carrying the border, the glyph and the severity word only — all of which are graphics or large enough to sit at 3:1, which 4.02 clears. Buildable today, adds no hue, but breaks the symmetry with attention, whose body text *is* {colors.warning}.
3. **Drop the tint for problem** — {colors.danger} border and glyph on {colors.bg-elevated} (4.83:1). Symmetric with nothing, and the most severe note becomes the least tinted.

**Decided 2026-08-05 (designer's call, owner-delegated): resolution 1 — {colors.danger} becomes `#b91c1c` in light mode.** `danger-dark` (`#fb7185`) is untouched; the dark half already passed.

**Why 1, and why the "closed token set" objection does not hold.** The closed-set rule bars *adding a hue*; this changes one token's value inside its own hue, which is the same kind of move as the {colors.on-accent} amendment made three sections above. What settles it is the consumer census rather than taste:

**Consumer census — all 21 `var(--color-danger)` rules in `app.css`, read 2026-08-05.** `color` at 1043, 1168, 1930, 2172, 2723, 2778, 3101, 3143, 3230, 3493, 3621, 4021, 4317, 4662, 5255, 5448; `border-color` at 1047, 3622; `color-mix(… 32%, transparent)` borders at 1170, 4664; `fill` at 3131 (the sell marker). **Not one of them uses the token as a background.** `.button-danger` (3609-3624) is an outline button — danger text and border on `transparent`. Every consumer therefore takes the token as ink or as an edge, and darkening ink on a light ground can only raise a ratio: there is no call site where the change trades one failure for another. Resolutions 2 and 3 buy the same one component and leave `.alert-error` and the other twenty consumers where they are.

**The chosen value, measured** (same method as the tables above; the method reproduces the archived `text-muted / danger-soft = 4.91` row exactly):

| Pair | `#dc2626` | `#b91c1c` | Verdict at `#b91c1c` |
|---|---|---|---|
| danger / danger-soft #ffe4e6 | **4.02** | **5.39** | pass normal text, with 0.89 of headroom |
| danger / bg-elevated #ffffff | 4.83 | **6.47** | pass |
| danger / bg #f6f7fa | 4.51 | **6.04** | pass |
| danger / bg-muted #eef1f6 | **4.27** | **5.71** | pass — a second failure closed on the way |

**The cost, stated rather than absorbed:**

- Four rows of the computed contrast table are recomputed (done below, in this same edit) and every future citation of `#dc2626` in this folder is wrong.
- Light-mode red is visibly darker — losses, destructive borders and the sell marker all shift one step toward maroon. Against {colors.positive} `#047857` (5.12:1 on canvas) the pair is now closer in weight, which reads as more consistent, not less.
- The declared {colors.tx-sell} token (`#ef4444`) diverges *further* from what the build actually renders for a sell marker, because `app.css:3131` resolves `--color-danger` and defines no `--color-tx-*` at all. The divergence is pre-existing — the frontmatter implies a knob that cannot be turned — and is now recorded in the note above the computed contrast table; darkening widens it and does not create it. What closes it: define the four `tx-*` tokens, or state the aliasing in this section.
- Two declarations move: `:root` (app.css:20) and `[data-theme="light"]` (app.css:114). The two dark declarations (83, 144) are untouched.

Until the token lands in `app.css`, `.alert-error`'s 4.02:1 stands as a live contrast defect (listed under Violations). The **spec** side of the gate is closed: {components.data-note}.problem is now buildable and no longer blocks the Wealth data-quality story.

### Computed contrast table (binding)

**Carried in 2026-08-05 (designer, owner-delegated).** Rows below are transcribed verbatim from `../ux-designs/ux-portfolixir-2026-06-12/review-accessibility.md` (2026-06-13), which is now marked superseded for this table: it sat in an archived review folder for a closed session, so nothing updated it when a token moved and nothing pointed a reviewer at it. This section is the copy of record. When a token value changes, the affected rows are recomputed here in the same commit.

Thresholds: normal text 4.5:1 · large text (≥24px / 18.7px bold) and UI components/graphics 3:1. "Large-only" = passes 3:1 but not 4.5:1.

**Recomputed 2026-11-03 (Sprint 23 C2, plan D-11; board `mockups/ux-design-2026-11-02-sprint23/04-number-colours`, pick Q7 C): the gain and loss rows, after {colors.positive} and {colors.danger} became aliases of the brand teal and coral** — light `#0f766e` / `#ce1b42`, dark `#2dd4bf` / `#fb7185` (danger-dark unchanged). Each row gives its old figure beside the new one. New rows measure both on {colors.danger-soft}, light and dark (the tint composited over the panel), as the board's table does. Every pair clears 4.5:1; the thinnest margins are the brand coral's own: danger on danger-soft at 4.53:1 and positive on it at 4.56:1, the same figures as the accent-coral and accent-teal rows, because they are the same colours. `CssAccentContrastTest` computes these rows from `app.css`.

**Recomputed 2026-10-08 (issue 1170): the chart rows, against {colors.bg}.** `.chart-frame` paints `--color-bg` in both themes — the token both halos took in Sprint 19's closing act — not {colors.chart-surface}, the card colour the four marker rows were measured against. Each marker row keeps its colour and gives its chart-surface figure beside the new one. New rows give the markers as the build paints them (`--color-positive` for buy, `--color-danger` for sell) and the axis text (`--color-text-muted`, the 9 px values and dates), each on the frame. One pair is under its floor, as it was on chart-surface: `#10b981` on the light frame, 2.37:1 against 3:1 for graphics — a colour the light build does not paint; the light buy marker it paints, `#047857`, measures 5.12:1. Every other chart pair clears its floor. The commitments above (meaningful graphics ≥ 3:1 against {colors.chart-surface}) and `{components.chart-frame}`'s background still name chart-surface; which surface the chart should be is not this recomputation's to settle.

**Settled 2026-10-31 (issue 1200, variant A): the chart is the frame's {colors.bg}, as built.** The build is the reference, and no picture changes: the graphics commitment, the category-swatch rule and `{components.chart-frame}`'s background now name {colors.bg}, the colour `.chart-frame` paints in both themes, and every chart row below is already measured against it. {colors.chart-surface} stays a token for what still paints it, not the chart. The light {colors.tx-buy} was `#047857` (frontmatter), measured in the "buy marker as built" row at 5.12:1 — the brand teal `#0f766e` at 5.11:1 since 2026-11-03 (Sprint 23 C2); the `tx-buy-dark #10b981` light row measures {colors.tx-buy-dark} on the light frame, a pairing the build never paints and no light surface may use, kept to show why the light token is the darker green.

**Recomputed 2026-10-03 (Sprint 18 pick H5, issue 908): the coral rows, after {colors.accent-coral} was darkened from `#e11d48` to `#ce1b42` in light mode.** Every other figure in the table was re-checked to two decimals and is correct. One verdict was inverted and is corrected ("accent-coral / bg-elevated 4.70 — fail normal text": 4.70 passed). New rows give every accent on the surfaces where a remedy link actually sits — {colors.bg-muted} (note-severity data note), {colors.warning-soft} (attention) and {colors.danger-soft} (problem). The "selected" rows are re-keyed to the accent tints: since issue 644 `--color-selected` is `var(--color-accent-soft)`, so `#ede9fe` was only the violet case, and `selected-dark #1f2c42` cited a colour `app.css` no longer has. **The thinnest margins are stated, not absorbed:** coral on coral-soft and on danger-soft (the same `#ffe4e6`) clears the bar by 0.03, teal on danger-soft by 0.06; lightening either tint later reopens those rows.

**Recomputed 2026-08-05 (accessibility pass): the four `{colors.danger}` rows**, after the token was darkened from `#dc2626` to `#b91c1c` to close the danger-tint gate. The `#dc2626` figures are kept in the gate section above as the before/after evidence and are wrong everywhere else. The `{colors.tx-sell}` rows below still cite `#ef4444`, the declared token; the build resolves `--color-danger` for that marker and defines no `--color-tx-*` (Violations), so the shipped light-mode sell marker now measures 6.47:1 on {colors.chart-surface}, not the 3.76:1 this table records for the token (6.04:1 on {colors.bg}, the chart frame it sits on — issue 1170).

| Pair | Ratio | Verdict | Where used |
|---|---|---|---|
| **Light mode** | | | |
| text #0e141b / bg #f6f7fa | 17.28 | pass | body copy on canvas |
| text / bg-elevated #ffffff | 18.51 | pass | panels, tables, inputs |
| text-muted #5a6577 / bg | 5.50 | pass | secondary text |
| text-muted / bg-elevated | 5.89 | pass | table meta, hints |
| text-muted / bg-muted #eef1f6 | 5.21 | pass | table heads |
| text-subtle #94a0b4 / bg | **2.47** | **fail (all uses)** | tertiary/disabled text |
| text-subtle / bg-elevated | **2.64** | **fail (all uses)** | tertiary in panels/tables |
| text-soft #8b7f9f / bg | **3.48** | **fail normal text** (3:1 large-only) | decorative-tertiary violet step |
| accent-violet #7c3aed / bg | 5.32 | pass | accent text (stat values until rule C, 2026-11-03) |
| accent-violet / bg-elevated | 5.70 | pass | links and controls on cards |
| accent-teal #0f766e / bg | 5.11 | pass | teal accent text |
| accent-teal / bg-elevated | 5.47 | pass | teal links and controls on cards; the same colour as {colors.positive} since 2026-11-03 |
| accent-coral #ce1b42 / bg | 5.08 | pass (was 4.38 at `#e11d48`, fail) | coral accent text, link text |
| accent-coral / bg-elevated | 5.44 | pass (was 4.70 at `#e11d48` — a pass the table had marked "fail") | links in panels and tables; the same colour as {colors.danger} since 2026-11-03 |
| accent-violet / violet-soft #ede9fe | 4.80 | pass | active nav, alert-success |
| accent-teal / teal-soft #ccfbf1 | 4.86 | pass | active nav, alert-success |
| accent-coral / coral-soft #ffe4e6 | 4.53 | pass, 0.03 of headroom (was 3.91, fail) | active nav wash, alert-success |
| accent-violet / bg-muted #eef1f6 | 5.03 | pass | a remedy link in a note-severity data note |
| accent-teal / bg-muted | 4.83 | pass | same |
| accent-coral / bg-muted | 4.81 | pass (was 4.15, fail) | same |
| accent-violet / warning-soft #fffbeb | 5.50 | pass | a remedy link in an attention data note |
| accent-teal / warning-soft | 5.28 | pass | same |
| accent-coral / warning-soft | 5.25 | pass (was 4.53) | same |
| accent-violet / danger-soft #ffe4e6 | 4.75 | pass | a remedy link in a problem data note |
| accent-teal / danger-soft | 4.56 | pass, 0.06 of headroom | same |
| accent-coral / danger-soft | 4.53 | pass, 0.03 of headroom (was 3.91, fail) | same |
| positive #0f766e (the brand teal) / bg | 5.11 | pass (5.12 at `#047857`) | gains on canvas |
| positive / bg-elevated | 5.47 | pass (5.48 at `#047857`) | gains in tables/cards |
| positive / danger-soft #ffe4e6 | 4.56 | pass, 0.06 of headroom | a gain inside a problem data note |
| danger #ce1b42 (the brand coral) / bg | 5.08 | pass (6.04 at `#b91c1c`) | losses, destructive |
| danger #ce1b42 / bg-elevated | 5.44 | pass (6.47 at `#b91c1c`) | losses in tables |
| danger #ce1b42 / bg-muted #eef1f6 | 4.81 | pass (5.71 at `#b91c1c`) | losses in table heads and wells |
| danger #ce1b42 / danger-soft #ffe4e6 | 4.53 | pass, 0.03 of headroom (5.39 at `#b91c1c`) | problem-severity data note |
| warning #b45309 / bg | 4.69 | pass | stale timestamps |
| warning / bg-elevated | 5.02 | pass | warning alerts |
| tx-buy-dark #10b981 / bg #f6f7fa (the chart frame) | **2.37** | **fail 3:1 graphics** (2.54 on chart-surface) | not painted: `#10b981` is {colors.tx-buy-dark}; the light {colors.tx-buy} is `#0f766e`, the row after next (issue 1200; Sprint 23 C2) |
| tx-sell #ef4444 / bg (the chart frame) | 3.51 | pass 3:1 graphics (fail as text; 3.76 on chart-surface) | not painted: the build uses `--color-danger`, the sell marker as built below (issue 1200) |
| buy marker as built, positive #0f766e / bg (the chart frame) | 5.11 | pass 3:1 graphics | light buy markers (`--color-positive`) |
| sell marker as built, danger #ce1b42 / bg (the chart frame) | 5.08 | pass 3:1 graphics | light sell markers (`--color-danger`) |
| chart axis, text-muted #5a6577 / bg (the chart frame) | 5.50 | pass | axis values and dates, 9 px |
| text / accent-soft (selected): violet #ede9fe · teal #ccfbf1 · coral #ffe4e6 | 15.59 · 16.43 · 15.42 | pass | selected-row content |
| text-muted / accent-soft (selected): violet · teal · coral | 4.96 · 5.23 · 4.91 | pass | selected-row meta |
| **Dark mode** | | | |
| text-dark #e6eaf1 / bg-dark #0b0f14 | 15.93 | pass | body copy |
| text-dark / bg-elevated-dark #131a23 | 14.51 | pass | panels |
| text-muted-dark #8b97a8 / bg-dark | 6.49 | pass | secondary |
| text-muted-dark / bg-elevated-dark | 5.91 | pass | table meta |
| text-subtle-dark #5c667a / bg-dark | **3.33** | **fail normal text** (3:1 large/UI only) | tertiary/disabled |
| text-subtle-dark / bg-elevated-dark | **3.03** | **fail normal text** (3:1 borderline) | tertiary in panels |
| text-soft-dark #c4b5fd / bg-dark | 10.41 | pass | decorative violet step |
| accent-violet-dark #a78bfa / bg-dark | 7.06 | pass | accent text (stat values until rule C, 2026-11-03) |
| accent-violet-dark / bg-elevated-dark | 6.43 | pass | links and controls on cards |
| accent-teal-dark #2dd4bf / bg-dark | 10.32 | pass | teal accent |
| accent-coral-dark #fb7185 / bg-dark | 7.14 | pass | coral accent |
| accent-violet-dark / violet-soft-dark composite (#242339 over bg-dark) | 5.61 | pass | active nav text in wash |
| positive-dark #2dd4bf (the brand teal) / bg-dark | 10.32 | pass (10.00 at `#34d399`) | gains |
| positive-dark / bg-elevated-dark | 9.40 | pass (9.11 at `#34d399`) | gains in panels |
| positive-dark / danger-soft-dark composite over bg-elevated-dark | 8.51 | pass | a gain inside a problem data note |
| danger-dark #fb7185 (the brand coral) / bg-dark | 7.14 | pass | losses |
| danger-dark / bg-elevated-dark | 6.50 | pass | losses in panels |
| danger-dark / danger-soft-dark composite over bg-elevated-dark | 5.89 | pass | problem-severity data note |
| warning-dark #fbbf24 / bg-dark | 11.51 | pass | stale timestamps |
| tx-buy-dark #10b981 / bg-dark #0b0f14 (the chart frame) | 7.58 | pass (6.90 on chart-surface-dark) | not painted: the build uses `--color-positive` (`#2dd4bf` dark since Sprint 23 C2), the buy marker as built below (issue 1200) |
| tx-sell #ef4444 / bg-dark (the chart frame) | 5.11 | pass (4.65 on chart-surface-dark) | not painted: the build uses `--color-danger` (`#fb7185` dark), the sell marker as built below (issue 1200) |
| buy marker as built, positive-dark #2dd4bf / bg-dark (the chart frame) | 10.32 | pass | dark buy markers (`--color-positive`) |
| sell marker as built, danger-dark #fb7185 / bg-dark (the chart frame) | 7.14 | pass | dark sell markers (`--color-danger`) |
| chart axis, text-muted-dark #8b97a8 / bg-dark (the chart frame) | 6.49 | pass | axis values and dates (dark) |
| accent-teal-dark / teal-soft-dark composite (#17383c over bg-elevated-dark) | 6.77 | pass | active nav text in wash, teal |
| accent-coral-dark / coral-soft-dark composite (#341a29 over bg-elevated-dark) | 5.89 | pass | active nav text in wash, coral |
| text-dark / accent-soft-dark composites over bg-elevated-dark (selected): violet #2b2c45 · teal #17383c · coral #341a29 | 11.24 · 10.44 · 13.13 | pass | selected-row content |
| text-muted-dark / the same composites (selected): violet · teal · coral | 4.58 · **4.25** · 5.35 | pass · **fail normal text** · pass | selected-row meta — the teal case is a recorded defect, not repaired by pick H5 (the Sprint 18 design pass, Part 9, lists it for filing) |

Reference (non-normative, decorative): light `border` 1.23:1 and `border-strong` 1.39:1 vs surfaces — fine as decoration since "surface tone first, border second" means borders never solely delineate interactive components; if a control's boundary relies on border alone (quiet buttons do: bg-elevated on bg is near-1:1), the 3:1 UI-component rule technically applies — covered by the focus-indicator finding for the interactive states that matter.

**Added 2026-08-05 (designer): the pairings the 2026-06-13 table never measured.** Computed from the hex values in `app.css` with the same method as the table above (WCAG 2.x relative luminance; translucent tokens composited over their stated base in sRGB, which reproduces the archived `#242339` composite exactly).

| Pair | Ratio | Verdict | Where used |
|---|---|---|---|
| **on-accent on the accent fills — light** | | | |
| on-accent #ffffff / accent-violet #7c3aed | 5.70 | pass | active segmented option, `.button-primary`, active view chip |
| on-accent #ffffff / accent-teal #0f766e | 5.47 | pass | same |
| on-accent #ffffff / accent-coral #ce1b42 | 5.44 | pass (4.70 at `#e11d48`) | same |
| **on-accent on the accent fills — dark** | | | |
| on-accent #ffffff / accent-violet-dark #a78bfa | **2.72** | **fail — all text sizes** | active segmented option, `.button-primary`, active view chip |
| on-accent #ffffff / accent-teal-dark #2dd4bf | **1.86** | **fail — all text sizes** | same |
| on-accent #ffffff / accent-coral-dark #fb7185 | **2.69** | **fail — all text sizes** | same |
| **the fix measured** | | | |
| bg-dark #0b0f14 / accent-violet-dark #a78bfa | 7.06 | pass | ink label on a dark-mode accent fill |
| bg-dark #0b0f14 / accent-teal-dark #2dd4bf | 10.32 | pass | same |
| bg-dark #0b0f14 / accent-coral-dark #fb7185 | 7.14 | pass | same |
| **warning on its tint** | | | |
| warning #b45309 / warning-soft #fffbeb | 4.84 | pass | attention data note, light |
| warning-dark #fbbf24 / warning-soft-dark composite #312b17 over bg-dark | 8.45 | pass | attention data note, dark |
| warning-dark #fbbf24 / warning-soft-dark composite #383423 over bg-elevated-dark | 7.47 | pass | attention data note inside a panel, dark |
| recomputing-cue in an attention note, warning #b45309 / warning-soft over bg-elevated | 4.84 | pass | the import correction's pending cue, light (2026-11-01, the γ closing act A-F7: the cue inherits the note's ink) |
| recomputing-cue in an attention note, warning-dark #fbbf24 / warning-soft-dark over bg-elevated-dark | 7.47 | pass | the same, dark; text-muted-dark #8b97a8 measured 4.22 there |

Three of these fail, and the failure is live in the build, not hypothetical: **`.button-primary` (app.css:1587-1591) and `.view-chip.is-active` (4771-4775) set literal `white` on `var(--color-accent)`, and `--color-accent` resolves to the `-dark` variant under `prefers-color-scheme: dark` and `[data-theme="dark"]` (app.css:73-101, 135-163).** In dark mode the primary button's label sits at 1.86–2.72:1 on its own fill. `.theme-choice.is-active` (684) and `.locale-link.is-active` (762) use `var(--color-on-accent)` and inherit the same failure.

**Decided 2026-08-05 (designer's call, owner-delegated): {colors.on-accent} becomes theme-dependent — `#ffffff` in light, `{colors.bg-dark}` (`#0b0f14`) in dark.** That is the whole fix; the three ratios above land at 7.06 / 10.32 / 7.14. This narrows, but does not overturn, the issue-449 "constant white" ruling: {colors.logo-plate} — the plate behind real image logos, which is what issue 449 was actually protecting — stays constant white in every theme. Only the text-on-an-accent-fill half moves, because a mid-lightness fill cannot carry white text at any size. Literal `white` in the two rules above is drift regardless and resolves through the token.

### Violations in the built UI (targets for correction, not licence)

- **Negative amounts render in the accent colour on the Wealth KPI cards.** `.stat strong { color: var(--color-accent) }` (app.css:983-990) colours every KPI value, sign-blind. This contradicts the rule two paragraphs up — gain/loss colour never re-keys with the accent — and, because there is no sign emphasis either, it also fails the colour-independence rule (UX-DR7) on the same element. Correction: signed values inside a stat card take {colors.positive}/{colors.danger} plus a sign, and only unsigned values take the accent. *Closed 2026-11-03 (rule C, Sprint 23 C2):* unsigned values take {colors.text} as well, so no figure takes the accent.
- **Semantic colour is applied only at total rows.** Row-level negatives render in body ink while the total renders red — the reader is shown that the sum is negative but not which rows made it so. Correction: the rule above ("wherever a sign exists, at every level").
- **{colors.warning-soft} is light-only — a live defect in the build, not a spec gap.** `--color-warning-soft: #fffbeb` is declared once in `:root` (app.css:41) and is overridden in neither the `prefers-color-scheme: dark` block (app.css:73-101) nor `[data-theme="dark"]` (app.css:135-163), while `--color-warning` *is* re-keyed to `#fbbf24` in both (app.css:84, 145). Every dark-mode surface that uses the pair therefore renders amber text on a near-white cream ground: `.alert-warning` (app.css:1935-1937) and two further rules at app.css:5589-5590 and 5685-5686. It breaks the dark/light parity rule under Do's and Don'ts today, on shipped screens.
  **Decided 2026-08-05 (designer's call, owner-delegated):** `--color-warning-soft: rgb(251 191 36 / 0.16)` in both dark blocks — the `-soft-dark` idiom of the accent tokens, i.e. the dark hue at 0.16 translucency, keeping `rgb()`-with-alpha notation for the same reason they do (the tint must composite over whatever surface it lands on). Measured: composited over {colors.bg-dark} it is `#312b17` and carries {colors.warning-dark} at **8.45:1**; over {colors.bg-elevated-dark} it is `#383423` at **7.47:1**. Both clear 4.5:1 with room, so the tint can also darken later without re-opening the ratio.
- **White text on the dark accent fills fails contrast, in the build.** `.button-primary` (app.css:1587-1591) and `.view-chip.is-active` (4771-4775) hard-code `white` on `var(--color-accent)`; `.theme-choice.is-active` (684) and `.locale-link.is-active` (762) use `var(--color-on-accent)`, which is `#ffffff` in every theme. In dark mode those labels measure 2.72 / 1.86 / 2.69:1 (see the computed table). Correction: the theme-dependent {colors.on-accent} decided above, resolved through the token — not through a literal `white`.
- **Two tokens are referenced but never defined, and fall back to hard-coded translucent grey** (recounted 2026-08-05; the earlier three-token claim was wrong in both directions):
  - `--color-border-subtle` — `.workspace-page`-adjacent rules at app.css:3649, 4285, 4337, all falling back to `rgba(127, 127, 127, 0.16)`. Correction: {colors.border}.
  - `--color-surface-hover` — app.css:3652, 3884, 4174, 4183, falling back to **three different greys**: `0.08`, `0.14`, `0.12`, `0.12`. A second inconsistency inside the first. Correction: {colors.hover}, one value.
  - `--color-surface` is **not** in this class: it is referenced at app.css:2135, 2208, 3066, 3396, 3681 and falls back to `var(--color-bg)` — a real theme token, so it follows the theme correctly. It is an undefined alias, not a theme hole; correction is cosmetic (reference {colors.bg} directly).
- **The accent is hard-coded to violet in six places** (app.css:2936, 3440, 3561, 3656, 3982-3983): the 30-day moving average, two drop-target borders, the selected-row edge, and the period buttons' active fill stay violet when the operator picks teal or coral. (app.css:720 is the accent-picker's own violet swatch and is correctly excluded.) Correction: `var(--color-accent)`.
- **`--color-selected` does not re-key with the accent, and it is a seventh, structurally worse case of the same defect (issue #644).** The token is a literal `#ede9fe` in `:root` (app.css:30), the `prefers-color-scheme: dark` block (93) and both `[data-theme]` blocks (124, 154), and appears in **no** `[data-accent]` block — those set only `--color-accent` and `--color-accent-soft` (app.css:165-177). Eight rules consume it (app.css:1433, 1460, 1638, 1854, 1894, 2081, 2908, 2994), including the selected-row treatment {components.selected-row} mandates, so under teal or coral **every selected row in the app stays violet**. Worse than the six above because it is a token-level break, not six rule-level ones. Correction: `--color-selected: var(--color-accent-soft)` inside each `[data-accent]` block, or drop the token and reference {colors.accent-soft} at the eight call sites. `--color-selected-dark` has the same shape and rides the same fix.
- **`--shadow-sm` is light-only.** Declared once in `:root` (app.css:43) and overridden in neither dark block (99-101, 160-162) nor `[data-theme="light"]` (130-132), all three of which do re-key `panel`, `md` and `sidebar`. Six rules consume it — `.accent-menu-trigger` (app.css:607), the base `button` rule (1082), `.data-table-wrapper` (1665), `.chart-tooltip` (3071), `.sunburst-tooltip` (4207) and `.bucket-picker` (5266), two of them with a hard-coded `rgba()` fallback that never fires because the token *is* defined — so every button and both chart tooltips carry a slate-tinted 5%-opacity shadow on the dark canvas, where a slate tint at 5% is invisible. **Same defect class as {colors.warning-soft}, and not previously named** — recorded 2026-08-05 because the shadow tokens are now in the frontmatter and the gap is legible from it.
  **Decided 2026-08-05 (designer's call, owner-delegated):** `--shadow-sm: 0 1px 3px rgb(0 0 0 / 0.5)` in both dark blocks, derived from the idiom the three shipped dark values already follow — black replaces the slate tint; the blur grows by the proportion `md` grows (22 → 28px, so 2 → 3px); the opacity takes `md`'s 0.5 because `sm` and `md` are the two levels that land on {colors.bg-elevated-dark}, while `panel` (0.08 → 0.32) and `sidebar` (0.16 → 0.42) sit on the canvas and need less. No measurement applies — a shadow is decoration and carries no contrast commitment; the idiom is the whole argument, which is why it is stated rather than implied.
- **`.alert-error` renders {colors.danger} at 4.02:1 on {colors.danger-soft}** (app.css:1167-1171), below the 4.5:1 text bar in light mode. **Correctable as of 2026-08-05:** the danger-tint gate is decided, so this closes by re-keying `--color-danger` to `#b91c1c` in `:root` (app.css:20) and `[data-theme="light"]` (114) — 5.39:1 — not by a call-site change.
- **Buy/sell chart markers are hue-only, and this file described the fix as shipped (issue #645).** `security_chart.ex:129-136` renders one `<circle class={"tx-marker tx-#{marker.type}"} r="4">` for both types and `app.css:3126-3132` changes only `fill`, so buy and sell differ in nothing but hue. That is the first example UX-DR7 gives, in both spines, of a distinction that must never be hue-only. The Inventory line claimed "shape-coded not hue-coded" as built; it is corrected there and the violation is filed here, on the same list as the accent-coloured negatives. Correction: render ▲ / ▼ paths instead of `<circle>`. The `<title>` children inside the markers are additionally unreachable, because the enclosing SVG carries `role="img"` and collapses its subtree — so the shape is the only channel that can carry this, which is why the requirement is not negotiable.

Avoid: introducing a fourth accent, using accent colors for gain/loss, gradients on content surfaces (gradients live only in the body backdrop, sidebar sheen, stat top bar, and active-nav wash).

## Typography *(carries the heading-ramp half of UX-DR14 — the spacing half is under Layout & Spacing, the locale-pill floor under Inventory → Top bar)*

Two families: **Inter** ({typography.body.fontFamily}) for everything human-readable, **JetBrains Mono** for machine-flavored data — chart axes, tooltips, code-like identifiers. **The app ships Inter** *(Sprint 30 F1, #1221; board `ux-design-2026-11-15-sprint30/03-shipped-font` A, plan D-4)*: the variable font, wght 100–900, in the latin and latin-ext subsets, normal and italic, as woff2 under `priv/static/fonts/` with its licence (`OFL.txt`, SIL Open Font License 1.1), from `@fontsource-variable/inter` 5.3.0; one `@font-face` per file in `app.css` with its subset's `unicode-range` and `font-display: swap`, served by the instance itself and never from another host (`font-src 'self'`). Every weight below lies in the variable range; static weights would draw 650, 740 and 760 as 700. A browser loads latin-ext only for a character in its range, and ⓘ, ≈ and → are in neither subset and come from the next family of `--font-sans`. The fallback stack after Inter stays: it is what a page draws in while the file loads or when it cannot. JetBrains Mono is named, not shipped: it sets code and the journal's raw values only, where no width floor is measured, and draws in the next mono of `--font-mono` where it is not installed. Money values use `font-variant-numeric: tabular-nums` so columns align — in every state, including mid-count-up, where proportional figures produce a visible wobble at constant digit count.

The ramp is density-first:

- {typography.body} — 13px/1.4 is the base (14px under 560px). This is a deliberate terminal density; do not inflate it.
- {typography.stat-value} — 30px/700, tabular: the "big number" voice for metric cards.
- {typography.page-title} — clamp(28px→42px)/780, the page identity on `.page-header h1`.
- {typography.section-title} — 20px/700 for `h2` inside a panel or workspace section.
- {typography.subsection-title} — 16px/680 for `h3`.
- {typography.topbar-title} — 15px/760: the page identity in the sticky top bar.
- {typography.control-label} — 12px/500, 0.04em: the shared voice of segmented options, tabs, period tokens and quiet disclosure summaries. One size for one class of control.
- {typography.nav-group-head} and {typography.stat-label} — small uppercase tracked labels; the only all-caps voices.
- {typography.chart-axis} — 9px mono inside SVG, 9 CSS px at every chart width (amended 2026-10-07, pick J5 A: the chart hook's `--chart-upx` undoes the viewBox's scaling; on a chart at most 760 px wide, or when a value is wider than the gutter, the values sit inside the plot on their grid lines).

Inter is used at variable-font weights (500, 540, 600, 650, 680, 700, 740, 760, 780) — fine-grained weight is the primary hierarchy device, not size. **Weight changes on state must be width-reserved** ({components.width-reserve}).

**Closed since 2026-06-13:** the heading ramp gap. `--text-h1/h2/h3` size and weight tokens exist (app.css:60-65) and are pinned by `test/invariants/css_spacing_scale_test.exs`.

**Residual gaps:**

- The ramp is adopted on `.page-header h1`, `.panel h2/h3` and `.workspace-section h2/h3` only. Section headings written as anything else — `.detail-section-title` renders 13px/600 uppercase muted (app.css:2727) — sit off the ramp. Every heading resolves to h1, h2 or h3; there is no fourth step and no bespoke heading.
- 53 of 158 `font-size` declarations in app.css are in `rem`/`em`, the rest in `px`. Mixed units make the ramp unenforceable by inspection. **[ASSUMPTION]** px is the unit of record, matching the token definitions; closes when a lint rule or a review convention is agreed.

## Layout & Spacing *(carries the spacing-scale half of UX-DR14, and UX-DR15 in full — every wide block owns its scroller)*

The shell is a fixed left sidebar ({spacing.sidebar-width}) plus a sticky, blur-backed top bar ({spacing.topbar-height}). On desktop the sidebar collapses to an icon rail ({spacing.sidebar-rail}) via the toggle; content reflows. Workspace pages are full-bleed vertical stacks of `.workspace-section` bands separated by 1px borders, padded {spacing.section-pad-block} block / {spacing.section-pad-inline} inline; card grids use `repeat(auto-fit, minmax(220px, 1fr))` with {spacing.4} gaps. **A page whose blocks are not all bands gives the others the band's gutter** — {spacing.section-pad-inline} inline, the heading {spacing.section-pad-block} above and the last block as much below — so nothing starts at the screen's or the sidebar's edge (issue 873: the classification detail, whose only band is the plan editor; the floor is the 16 px issue 790 built).

**The spacing scale exists and is binding.** Eight steps on a 4px base ({spacing.1} … {spacing.8}, app.css:51-58), covering every margin, padding and gap. `test/invariants/css_spacing_scale_test.exs` enforces both that the tokens are defined and that they are actually adopted — the scale cannot be defined and then ignored. Values off the scale are permitted only for the structural constants listed in the frontmatter and for `clamp()` expressions that interpolate between two of them; anything else is drift.

Breakpoints (as built, and tokenised in the frontmatter so both spines reference one source): {spacing.bp-sidebar} — sidebar leaves the flow and becomes an off-canvas overlay (app.css:1200); {spacing.bp-dialog} — dialogs/menus go single-column, row context menus become bottom sheets (app.css:2005, 2175, 2344); {spacing.bp-density} — base font bumps to 14px, page subtitles hide, tables scroll horizontally (app.css:1271). Touch sizing is a pointer query, not a breakpoint: {spacing.touch-target} under `@media (pointer: coarse)` (app.css:4589, 4887, 4998, 5330, 5521), against {spacing.density-control} on desktop.

Media-query conditions cannot read CSS custom properties, so app.css necessarily keeps these as literals. The tokens are the documents' source of record; a literal in either spine is drift.

### Every wide block owns its scroller *(UX-DR15)*

`.workspace-page { overflow-x: clip }` (app.css:3935) is deliberate: `clip` does not create a scroll container, so the sticky select-toolbar keeps working and no stray over-wide child can scroll the whole page sideways. The consequence is equally deliberate and must be designed for — **a child wider than the viewport is truncated, not scrolled.** There is no page-level rescue.

Therefore, visually:

- Any block that can exceed the viewport width — data tables, chart label rows, legends, wide matrices — establishes its own `overflow-x: auto` container (`.data-table-wrapper`, `.table-scroll`).
- Every flex or grid child that contains such a block sets `min-width: 0`, or the container never shrinks and the scroller never engages.
- The scroller is visible as an affordance: the scrolled block sits in a bordered, radiused container so its edge reads as an edge, not as a cut.

This is the visual half of the rule EXPERIENCE.md carries as UX-DR15. **Census, 2026-08-05:** 23 `<table>` elements ship; **four** sit in a scroller — `securities_live.ex:265` (`.data-table-wrapper`), `portfolio_accounts_live.ex:82` (`.data-table-wrapper`), `snapshots_live.ex:333` and `:491` (`.table-scroll`). The other 19 do not. The full list, with the columns each can reach, is the Alignment inventory in EXPERIENCE.md → UX-DR15. The worst case is income's year × month matrix (`income_live.ex:148`, 15 columns) plus its flex label row `.income-bar-labels` (app.css:4113-4119), which has neither a scroller nor `min-width: 0` — the observed truncation of #560. Treated as a missing system rule; the next wide table reproduces it otherwise.

## Elevation & Depth

Elevation is tonal-plus-soft-shadow, never harsh. Four levels, both themes, in the `shadows` frontmatter block:

- {shadows.sm} — buttons, table wrappers, both chart tooltips. **The dark value is decided (2026-08-05) and not yet in `app.css`; see Violations.**
- {shadows.md} — popovers, context menus.
- {shadows.panel} — panels and stat cards: large blur, very low opacity, "soft glow" rather than drop shadow.
- {shadows.sidebar} — the sidebar's separation from content.

Dark mode swaps the slate tint for black at higher opacity because tonal contrast carries less there; the values are per level in the frontmatter rather than as a range, so a diff can be checked against them. The sticky top bar adds depth via translucency: 88% elevated-surface color with `backdrop-filter: blur(18px)`.

Hierarchy device of record: surface tone first, border second, shadow third. Tables and tree nodes use borders only. **Nothing inside a table gets a shadow** — the allocation table header currently renders two of four headers as white bordered boxes with shadow that overflow the header band, reading as stray buttons dropped into a header row. A cell is not a card.

Elevation encodes layer, never state. Selection, activity and severity are carried by the components below, not by lifting an element off the page.

## Shapes

Three radii: {rounded.sm} (6px) for tooltips, small chips, kebab buttons; {rounded.md} (8px) for buttons, inputs, nav links, chart frames, notes, menus; {rounded.lg} (12px) for panels and stat cards. Pills ({rounded.full}) are reserved for tiny status markers: locale pills, nav marker dots, splitter handles. Nothing is sharp-cornered; nothing larger than 12px. The feel is "crisp tool with softened edges."

Full-round is a *marker* shape, not a *control* shape. A pill-shaped interactive control reads as a badge and competes with the real badges; picking one of N options uses the segmented group ({components.selected-segment}), never a row of pills.

## Components

All components are hand-written CSS classes consumed by LiveView templates — no component library, no CoreComponents.

**Component census (corrected 2026-08-05 against the build; the earlier "two function components" was wrong):**

- **Three function-component modules under `components/`**, carrying six public function components: `app_shell.ex` (`shell/1`, `area_tabs/1`, `status_toast/1`, `icon/1`), `security_chart.ex` (`chart/1`), `view_switcher.ex` (`view_switcher/1`).
- **Two further function-component modules** colocated with their surface: `live/securities/logo_override_dialog.ex`, `live/securities/row_context_menu.ex`.
- **Five LiveComponents** (stateful, so they are not in the list above): `live/securities/column_picker.ex`, `filter_popover.ex`, `security_form_dialog.ex`, `split_wizard_dialog.ex`, and `live/portfolio_accounts/account_form_dialog.ex`.
- **Eight small inline hooks, all eight defined in `layout_view.ex`** — `ColumnPrefs`, `SecuritySplitPane`, `PositionedMenu`, `ChartCrosshair`, `SunburstTooltip`, `PPImportDrop`, `ClassificationDnD`, `AutoDismissToast`. `security_chart.ex` *consumes* `ChartCrosshair` via `phx-hook`; it defines none. The count-up hook approved 2026-08-05 (Motion) is the ninth and lands in the same file. *Recount 2026-09-23 (Sprint 14):* `ModalDialog` and `PopoverDisclosure` have since joined, `AutoDismissToast` has left (issue #566), and `DetailTabs` (issue 837 — the detail pane tab row's arrow-key half; Tab row overflow → keyboard contract) is the newest, all still in `layout_view.ex`.

### Selected state — three classes, and only three *(UX-DR16 appearance; mapping and the icon rule in EXPERIENCE.md. Reserved metrics: UX-DR18.)*

Five idioms are in the build today: solid accent pill (`.view-chip.is-active`), tint-plus-accent-text (`.segmented-control__option.is-active`, `.range-button.is-active`, `.chart-toggle.is-active`, `.icon-button.is-active`), solid fill inside a bordered container (`.period-buttons .button-mini.is-active`), gradient wash plus marker (`.nav-link.is-active`), underline (`.area-tab.is-active`, `.detail-pane-tab.is-active`), and tinted row (`.security-row.is-selected`, `.dnd-row.is-selected`). Several appear on the same screen. That is the drift being retired.

Three classes replace them. Every selectable control in the app maps to exactly one; a selected table row and an active tab are genuinely different things, which is why one idiom would be dogma and five is drift.

1. **Navigation and tabs → accent underline plus marker** ({components.selected-nav}). The sidebar keeps its established idiom — accent-soft gradient wash, accent-tinted border, 6px filled accent marker dot with halo — because it answers "where am I". Tabs get icon plus label plus a 2px accent underline, because they answer "which facet". Second-level tabs (inside Cash flow) are the same control, smaller and iconless. **One icon vocabulary app-wide:** a tab icon and the sidebar icon for the same destination are the same glyph, and no glyph carries two meanings. The funnel collision (`:filter` means "Views" in the sidebar and "filter" in the securities toolbar) is resolved below under Data note: the funnel keeps "filter", the Views entry takes `:bookmark`.
2. **Toggles, filters and period selection → segmented group with filled accent** ({components.selected-segment}). One bordered track, dividers between options, the active option filled {colors.accent} with {colors.on-accent} text. This absorbs `.segmented-control`, `.range-buttons`, `.chart-toggles`, `.period-buttons` and `.view-switcher`.
3. **Selection in lists and tables → tinted row with a left accent edge** ({components.selected-row}). {colors.selected} background plus a 3px inset accent edge on the leading side. The edge is what distinguishes selection from hover, which is a wash without an edge.

All three are width-reserved ({components.width-reserve}), **one mechanism per class, not a menu**: nav and tabs use invisible bold shadow text on the label; the segmented group uses a fixed track sized to its widest option in the active appearance; the row uses a permanently reserved 3px leading gutter. Three stories cannot pick three mechanisms for the same class.

Call sites that deviate today are enumerated in EXPERIENCE.md → Alignment inventory → UX-DR16.

### Data note — three severities, one component *(UX-DR17 appearance; rule defined in EXPERIENCE.md)*

{components.data-note} replaces four competing treatments (plain bullet list, amber inline highlight, unstyled grey prose, accent-bordered banner) and the ad-hoc chips (`.not-held-chip`, `.stale-chip`, `.no-quote-chip`, `.negative-holding-chip`).

| Severity | Meaning | Colour | Glyph | Word (source string) |
|---|---|---|---|---|
| Note | Context the operator may want | {colors.text-muted} on {colors.bg-muted} (5.21:1) | `:asterisk` | "Note" |
| Attention | Something to look at, nothing is wrong | {colors.warning} on {colors.warning-soft} (4.84:1 light, 8.45:1 dark) | `:alert_triangle` | "Attention" |
| Problem | Something is wrong and needs action | {colors.danger} on {colors.danger-soft} for border, glyph **and body text** (5.39:1 light, 5.89–6.46:1 dark) — the danger-tint gate is decided under Colors | `:alert_octagon` | "Problem" |

Glyphs and word decided 2026-08-05 (designer) — glyph rationale below, wording rule in EXPERIENCE.md Voice and Tone.

Colour is never the only channel (UX-DR7/UX-DR17). Consequence for the data-quality list: "valued at last trade price" is a **note**, "impossible negative holding quantity" is a **problem** — today they render identically, and the app's most important warning surface has the lowest visual weight on its page (a bare `<h2>` with default disc bullets, its actionable link styled like the surrounding prose).

**Placement is testable, not aspirational:** a data note lives **inside the same `<section>` element as the data it describes**, and its remedy control is a child of the note. The failing case is Wealth data quality, where the remedy button for one bullet sits ~1100px below it; a reviewer checks the element boundary, not the pixel distance.

**The remedy's touch target** *(Sprint 18 U4, issue 1013, board `ux-design-2026-10-02/06-touch-focus` H6.1, pick A)*: a `.link-button` remedy stays inside its sentence, and under `pointer: coarse` its hit area is 44 px tall — `padding-block: 13px` grows the box, `margin-block: -13px` gives the 18 px line back, so no note changes height. The box reaches into the neighbouring lines, which hold only text, and on a note's first or last line about 4 px past its border. Desktop is unchanged.

### Data quality — two surfaces, two components

The phrase "data quality" names two different blocks and they are not the same component.

**Overview → data quality is one line: {components.data-quality-line}.** This carries the decision taken in the 2026-07-12 design session and recorded nowhere until now — the decision log names its loss as "precisely the failure mode ADR-0038 exists to stop", so it lands here rather than staying a log entry:

> Data quality on the dashboard is **ONE line**, rendered **only when N > 0**, with **no green all-clear badge**, linking to a **pre-filtered** securities list.

**Adopted 2026-08-05, unchanged; built state re-verified 2026-09-15 (issue 798).** `dashboard_live.ex` renders the line as specified: one `{components.data-note}` (`data-role="data-quality-line"`) at the highest severity present, only when a count is non-zero, each count linking to the pre-filtered list — the URL-addressable `dq` and filter params landed with issues 651 and 688 on 2026-08-14. The Overview's KPI strip (Components → Overview KPI strip) carries the freshness *fact* in its quotes cell; this line stays the *finding*.

**Retired securities (PR #1102, 2026-10-05):** a hygiene finding's count and the list its link opens both leave retired securities out. The asset-class finding is a column filter, not a `dq` predicate, so its link carries `filter[]=is_retired:is_false`, which the list shows as a removable chip. Board: [mockups/retire-fix-2026-10-05/01-class-link.html](mockups/retire-fix-2026-10-05/01-class-link.html).

**The quote finding says its scope, and the line's first finding its noun** *(2026-10-06, issue 1081, Sprint 19 PR α M6; board `mockups/ux-design-2026-10-04/01-overview-total`, pick J1.2 A and "found while drawing" 3)*: the quote finding — the one the strip's basis line about held positions would otherwise contradict — reads "25 Wertpapiere im Katalog ohne Kurs seit 7 Tagen", the catalog-wide count its link opens, as the strip's cell now says too; the class and logo findings say no scope word. **The line's first finding always carries its noun:** when no quote finding opens it, the class or logo finding that does reads "4 Wertpapiere ohne Anlageklasse" / "6 Wertpapiere ohne Logo"; a later finding keeps its short form ("· 4 ohne Anlageklasse"). The line counts nothing it did not count before: what the total leaves out is the value card's note (Components → The Overview's value card), not a count on this line (J1 B was not built). A count of N opens a list of N: `?dq=stale_quote` and `?dq=missing_logo` leave out benchmarks and retired securities as their counts do, and the asset-class count and its filtered list leave out retired securities and keep benchmarks (PR #1102); a test follows each of the three counts to its list.

**Held first, the catalogue in parentheses** *(2026-11-12, issue 1417, Sprint 29 D2; the owner's answer of 2026-11-07 to OQ-4, reversing J1.2 A above; board `mockups/ux-design-2026-11-12-sprint29/04-dq-held-first`, pick A)*: every set of securities on the line — stale quote, asset class, logo, two scales, implausible quote, currency mismatch — is counted over the **held** securities (`Catalog.DataQuality.count/2` with `holding_status: :held`; the class count keeps `is_retired: false`, so a held count never exceeds the catalogue's), and its link opens the list with the Held chip: `/securities?dq=stale_quote&holding=held` (the list's parameter is `holding`; the API's is `holding_status`), for the class finding `filter[]=asset_class:is_nil&filter[]=is_retired:is_false&holding=held`. **Anatomy of a clause:** the link with the held count and its noun; then, only where the catalogue count differs, one space and `<span class="dq-catalog" data-catalog-of="dq-…">(<a href="/securities?dq=…">im Katalog 26</a>)</span>` (English "(26 in the catalog)"), the parentheses outside the link, the span and its link in `--color-text-muted` (`.dq-catalog a { color: inherit }`), so the held count stays the clause's figure; then the effect clause, if any (`data-effect-of`); then the " · " separator. With equal counts there is one link and no parenthesis. Scope words: the quote, two-scales, implausible and currency findings say "gehaltene" ("19 gehaltene Wertpapiere ohne Kurs seit 7 Tagen", "eine gehaltene Anleihe auf zwei Skalen bepreist", "ein gehaltenes Wertpapier, dessen Anbieter eine andere Währung meldet als seine eigene"); a class or logo finding that opens the line says it too ("4 gehaltene Wertpapiere ohne Anlageklasse"), its short form after the first stays "4 ohne Anlageklasse". The effect clauses lose their conditional, every counted security being in the total: "— sie zählt / jede zählt in der Summe oben hundertfach zu hoch oder zu niedrig", "— seine / ihre Kurse sind womöglich in der falschen Währung gespeichert; sein / ihr Wert in der Summe oben ist daher falsch". A clause appears only while its held count is above zero, and the severity follows the held counts; with every held count 0 the line names no security (board ⑤), and the section is absent unless a ledger check keeps it — the catalogue sets stay on Wertpapiere's data-quality chips and `?dq=`, and over `GET /api/v1/securities?data_quality=…`. The ledger's three checks count bookings and are unchanged. At 390 px the parenthesis wraps with its clause (board ④). B, the catalogue counts gathered as one last clause, was not built (plan D-6).

**The line counts the bonds priced on two scales** *(2026-10-06, issue 1068, Sprint 19 PR α M7, plan D-15; board `mockups/ux-design-2026-10-04/01-overview-total`, pin 5)*: a fourth finding closes the line, "eine Anleihe auf zwei Skalen bepreist" / "2 Anleihen auf zwei Skalen bepreist" (`data-role="dq-two-scales"`; English "one bond priced on two scales"), the singular in words as the line's other findings write it, always with its noun, linking to `/securities?dq=two_scales` — a `Catalog.DataQuality` predicate, so the count is the length of the list it opens (issue 705). It counts both directions and is **catalog-wide on purpose**, keeping sold-out, retired and benchmark bonds, as `missing_fx` keeps its rows: what such a bond inflates or deflates a hundredfold is not only today's total but its booked history — its past values and its realized result — which stays wrong until its bookings or quotes are corrected. While it is non-zero the note takes **problem**, the highest severity present (UX-DR17), above a stale quote's attention. This amends the sentence under "Settled here" (Securities detail → bond master data) that the line does not count the finding. On the securities page the condition is a removable chip, "Auf zwei Skalen bepreist", as `missing_logo`'s is; it has no one-tap chip. **It says what it does to the total above** *(2026-10-31, issue 1121, the card half, Sprint 21 γ1; board `mockups/ux-design-2026-10-09/01-overview` ③, pick N3 A)*: after its link, outside it, in the note's body ink, the effect clause "— gehalten zählt sie in der Summe oben hundertfach zu hoch oder zu niedrig" / "— gehalten zählt jede in der Summe oben hundertfach zu hoch oder zu niedrig" (English "— if held, it counts a hundredfold too high or too low in the total above" / "— each one held counts …"; `<span data-effect-of="dq-two-scales">`), conditional because the count is catalog-wide and only a held bond is in the total. The link keeps the count and its noun alone, so it still names the list it opens.

**The list the count opens names each bond's direction and remedy** *(issue 1121's list half, Sprint 21, board `ux-design-2026-10-09/02-securities`, pick N3.2 A)*: under `?dq=two_scales` the securities list carries Wealth's two notes as a block between the removable chips and the list, the forward note first, one **problem** note per direction present (UX-DR17: one finding per note, because consequence and remedy point opposite ways), in one `role="status"` region (`data-role="securities-dq-notes"`; the notes `securities-dq-two-scales` and `securities-dq-two-scales-reverse`), in the slot where `missing_logo`'s bulk action sits. The entries are W2's (`PortfolioLive.two_scales_entries/1`): the name linking to the tab where the fix is made (forward → Transaktionen, the booked quantity; reverse → Kurse, the stored quotes), the neutral "ohne Anlageklasse" badge where the bond shows none, and "(Kurs 97,25 · Preis je Stück 0,985)" as `Format.exact` writes them. The notes read the findings over the rows the list shows, which `Catalog.DataQuality` narrowed by the same guard, so a count of N opens a list of N and the notes name exactly the rows below, also under a search (issue 705). **One clause differs from Wealth's sentence:** Wealth says "zählt hundertfach zu hoch in den Summen", because its notes follow the page's scope; this list is catalog-wide on purpose (sold-out, retired and benchmark bonds stay, D-15), so the clause reads "zählt hundertfach zu hoch, **wo immer sie bewertet wird**" ("wherever it is valued"; the plural "wo immer sie bewertet werden"), true for a held bond's total, a sold bond's past values and a benchmark's comparison alike — J1.2's rule, a scope word where the scope differs. **Rule ②:** `.workspace-panel > .securities-dq-notes` is a flex column with the `--space-2` gap and `margin: 12px clamp(14px, 2.2vw, 24px) 0`, the gutter of `.workspace-panel > .alert-success` and Wealth's `[data-role="dq-notes"]`; `.workspace-panel > .dq-bulk-action`, the missing-logo list's "Logo-Suche für alle wiederholen" in the same slot, takes that margin too (it started at the panel's edge; the board's found while drawing 2). At 390 px the notes fill a phone screen before the first row; the list is the finding's own page, so nothing is collapsed.

**The line counts the held securities whose quotes do not match their own bookings** *(2026-10-09, issue 1101, Sprint 20 β B4, plan D-7; board `mockups/ux-design-2026-10-07/02-money-findings`, pick L2 A)*: a fifth finding, after two scales, "2 gehaltene Wertpapiere, deren Kurse nicht zu ihren Buchungen passen" / "ein gehaltenes Wertpapier, dessen Kurse nicht zu seinen Buchungen passen" (`data-role="dq-implausible-quote"`; English "2 held securities whose quotes do not match their bookings" / "one held security whose quotes do not match its bookings"), linking to `/securities?dq=implausible_quote` — a `Catalog.DataQuality` predicate, so the count is the length of the list it opens (issue 705). **It carries its scope word**, "gehaltene", because the line otherwise counts the catalog (J1.2): the set is the held securities, retired and benchmark ones kept, for which a buy, a sell or a priced inbound delivery has a stored quote, on its day or the latest within 7 days before it, below half or above twice the booked price per unit; a security on two scales is left to that finding. It always carries its noun, as two scales does. While it is non-zero the note takes **problem**, the highest severity present (UX-DR17): the finding is a contradiction between two stored facts about one day, so a value or a cost in the totals is wrong — "the data contradicts itself; the figure cannot be trusted", not attention's "the figure stands". A tenfold error is not quieter than two scales' hundredfold one because another rule caught it. On the securities page the condition is a removable chip, "Kurs passt nicht zu Buchungen" / "Quote does not match bookings", as `two_scales`' "Auf zwei Skalen bepreist" is; it has no one-tap chip. The Overview's value card says nothing about it: a wrongly valued row is not left out of the total, so J1 A's note does not name it, and this line is the alarm (board 02, found while drawing 12) — **the line says what the finding does to the total above** *(2026-10-31, issue 1121, the card half; pick N3 A)*: after its link, outside it, "— sein Wert in der Summe oben oder sein Einstand ist daher falsch" / "— ihr Wert in der Summe oben oder ihr Einstand ist daher falsch" (English "— so its value in the total above, or its cost, is wrong" / "— so their value …"; `<span data-effect-of="dq-implausible-quote">`), in Wealth's own words. The card, its note and both severities are untouched: #703's split (the Overview counts, Wealth names) stands, and the clauses need only the line's counts, no new read.

**The line counts the securities whose provider reports another currency** *(2026-11-09, issue 1415, Sprint 28 Q3, plan D-6; board `mockups/ux-design-2026-11-08-sprint28/05-currency-mismatch` ② and ③)*: one clause after the implausible series and before the ledger's checks, "2 Wertpapiere, deren Anbieter eine andere Währung meldet als ihre eigene" / "ein Wertpapier, dessen Anbieter eine andere Währung meldet als seine eigene" (`data-role="dq-currency-mismatch"`; English "2 securities whose provider reports another currency than their own" / "one security whose provider reports another currency than its own"), always with its noun, linking to `/securities?dq=currency_mismatch` — a `Catalog.DataQuality` predicate over the `provider_currency` each quote sync stores, so the count is the length of the list it opens (issue 705). Like the stale-quote count it leaves out benchmarks and retired securities, and a security no sync has read a currency for is not yet known, never counted. **It says what it does to the total above**, after its link and outside it (`<span data-effect-of="dq-currency-mismatch">`): "— ihre Kurse sind womöglich in der falschen Währung gespeichert; gehalten ist ihr Wert in der Summe oben daher falsch" / "— seine Kurse … gehalten ist sein Wert …" (English "— their quotes may be stored in the wrong currency; if held, their value in the total above is wrong" / "— its quotes … if held, its value …"), conditional because the set counts the catalog. While it is non-zero the note takes **problem** (UX-DR17): a value in the total is wrong, as for the implausible series. On the securities page the set is a **one-tap chip**, „Währung abweichend“ / "Currency mismatch" (`#sec-chip-currency_mismatch`), right after „Kein Wechselkurs“ in the chip row, pressed under `?dq=currency_mismatch` and never repeated as a removable chip; the filter control's select names it with the same words. No new surface.

**The line counts the ledger's three checks, and each opens the history on its rows** *(2026-11-03, Sprint 23 V1; R6 of Sprint 22, issues 1292 and 1290, and issue 1371's check, ADR-0053 amendment of 2026-11-02; board `mockups/ux-design-2026-11-02-sprint23/01-coverage` ①a, picks Q1 A and Q2 problem)*: the three read-only checks an agent reads over the API — `GET /api/v1/transactions/cash_mismatch`, `GET /api/v1/transactions/rate_only`, `GET /api/v1/splits/incomplete` — close the line in that order, each only above zero, each in the line's shape: the count with its noun as the link, then its effect after the link and outside it (`data-effect-of`, issue 1121). "eine Buchung, deren Betrag nicht zu Menge × Preis, Gebühren und Steuern passt" / "%{count} Buchungen, deren Betrag …" (`data-role="dq-cash-mismatch"`) with "— Kontostand und Einstand lesen daher verschiedene Beträge"; "ein Kauf oder Verkauf in Fremdwährung mit Wechselkurs, aber ohne Betrag" / "%{count} Käufe oder Verkäufe …" (`dq-rate-only`) with "— er bucht Menge × Preis ohne Umrechnung aufs Konto" / "— sie buchen …"; "ein Split, dem ein Portfolio fehlt, das das Wertpapier hielt" / "%{count} Splits, denen je ein Portfolio fehlt, …" (`dq-incomplete-split`) with "— dort sind die Lots geteilt, der Bestand nicht". While any is non-zero the note takes **problem** (UX-DR17), above a stale quote's attention: each can make a figure wrong. **Each count is its read's row count** — `PortfolixirWeb.Transactions.LedgerChecks` calls the read's own domain function, never a second query — and each link opens **`/transactions?dq=cash_mismatch`, `?dq=rate_only` or `?dq=incomplete_split`**, the history's second URL-driven filter beside `?since=`, showing exactly the read's rows (a split event's booked rows, its `transaction_ids`); a `dq` value that names no check filters nothing. The filtered history carries, between the chips and "More filters", one **clamped problem note** (`#transaction-dq-note`, the I1 clamp): the count first ("Gefiltert: 1 Kauf oder Verkauf, dessen Betrag …"), then the read's note and remedy in the operator's words, ending "Nichts wird automatisch geändert."; its actions hold „Alle Buchungen zeigen“ (a patch to `/transactions`), and for splits of one security „Split erfassen“ on that security first. The split note names each missing portfolio: security · ratio · date, the portfolio and the shares it held entering the date. A check that lists nothing any more (repaired since the link was followed) shows a **note**-severity line in its place, never a problem with a zero. **A row's second line gives the figure the check compares**, under the amount in the cell-note's muted voice (`#transaction-list td.num .cell-note`, the anatomy of issue 1316) and on the phone row as a `phone-row__figure2`: "aus den Zahlen: 816,00" (the cash the figures give, beside the stored cash) and "Abrechnungsbetrag zum eigenen Kurs 0,93: 1.860,00 EUR" (the rate as stored, and the settlement amount it gives in the account's currency, before fees and taxes, beside the unconverted amount the ledger books — the figure the booking drawer's „Abrechnungsbetrag (EUR)“ takes, which with the 4,90 fees books the 1.864,90 the agent's PATCH states; the drawer opens with the stored rate in its Kurs field; stacked PR closing act, 2026-11-03); a split row has no amount and no second line. A changed-since chip keeps the `dq` filter; Reset clears both. Q1's alternative B (a section on the Imports page) was not built: a hand edit or an agent's PATCH produces a cash mismatch too, so the checks are not tied to imports.

**Wealth → data quality is a list of {components.data-note} rows**, one per finding, at the finding's own severity (`portfolio_live.ex`, `#portfolio-data-quality`). Since issue 792 each finding is one `AppShell.data_note`, glyph and word included, with its remedy inside, all in one status region `[data-role="dq-notes"]` under the section's `<h2>`: trade-priced positions (a note), positions valued at a stale quote, positions with no price, positions with no FX rate, pre-1970 booking dates and cash accounts with no FX rate (attention), impossible negative holdings, bonds priced on two scales, in each direction, and positions whose quotes do not match their own bookings (problem). Severity assignment is in EXPERIENCE.md → Alignment inventory → UX-DR17. **The notes keep a gap** *(2026-10-05, #1055; board `mockups/ux-design-2026-10-04/02-money-notes`, found while drawing)*: the status region is a flex column with the `--space-2` gap, the comparison's `.comparison-notes` precedent, so two stacked notes never touch.

**Wealth's eighth note, `dq-implausible-quote`** *(2026-10-09, issue 1101, Sprint 20 β B4, plan D-7; board `mockups/ux-design-2026-10-07/02-money-findings`, pick L2 A)*: a **problem** note after the other problem notes, naming the positions of the page's scope valued at quotes that contradict their own bookings (a security on two scales is left to its own note). Its sentence states the rule, the consequence and the remedy in that order, and links to `/securities?dq=implausible_quote`, as the stale-quote note's does: "2 gehaltene Positionen werden mit Kursen bewertet, die nicht zu ihren eigenen Buchungen passen (am Buchungstag unter der Hälfte oder über dem Doppelten des Preises je Stück); ihr Wert oder ihr Einstand ist daher falsch. Ihre Kursquellen prüfen (Ticker, Börse), dann die Buchungen:" (singular "Eine gehaltene Position wird … Ihre Kursquelle prüfen (Ticker, Börse), dann die Buchung:"; English "One held position is valued at quotes that do not match its own bookings (on a booking's day, below half or above twice the price per unit), so its value or its cost is wrong. Check its quote source (ticker, exchange), then the booking:"). The remedy puts the mapping first, then the booking: a mis-mapped ticker or a currency unit is the common cause, a mistyped price or a bond booked per piece the other. **Each entry names one booking**, the latest whose quote is outside the band, in `.dq-negative-entry`, the two-scales entries' inline block, one space between entries: the name, linking to the security's **Quotes** tab, then "(Verkauf 03.04.2026 zu 61,4 USD · Kurs 02.04.2026: 618,9 USD, das 10,08-Fache)" — kind ("Kauf" / "Verkauf" / "Einlieferung"; "buy" / "sell" / "inbound delivery"), date, booked price and currency, the quote's own date (the day before when none is stored on the booking's), the close, and the ratio with two places. The figures are `Format.exact`, as in the two-scales entries; the link holds the name alone.

**The unvalued-cash note prints each account's native balance** *(2026-10-05, #1055, Sprint 19 PR α M3; the same board's before/after)*: "2 Verrechnungskonten zählen nicht in die Summen, weil kein Wechselkurs zu EUR vorliegt: USD Settlement (1.850,00 USD), US Broker (60,00 USD)." — the balance in at least two decimals, with every further digit it carries (a balance below a cent reads "0,004 USD", never "0,00"), and the account's currency code: the shape the missing-FX note prints a native price in, nothing converted (UX-DR25 clause 2). It used to print "USD Settlement (USD)", the name and the code with no amount, in the note that says the total leaves the money out. It names only accounts that hold money: an empty account leaves nothing out of the total, as the performance walk counts it. The note stays a statement about today; what a balance did before its first rate is the contribution note's sentence (Wealth → Holdings → Performance, pick J2 A), which has a period.

**The icon vocabulary, enumerated (app.css has none of it — the set is `app_shell.ex` `icon_paths/1`, lines 428-535).** 36 named glyphs, all 24×24, `fill="none"`, `stroke="currentColor"`, `stroke-width="1.6"`, round caps and joins, plus a fallback clause that renders a bare `circle r="5"` for any unknown name: `dashboard · layers · bookmark · briefcase · folder · calc · bars · pie · chart_line · chart_bar · coins · tag · globe · building · compass · settings · monitor · sun · moon · plus · upload · filter · columns · search · trash · x · chevron_right · refresh_cw · ellipsis_vertical · copy · edit · archive · external_link · maximize · minimize · image`.

**The three severity glyphs — decided 2026-08-05 (designer's call, owner-delegated). The set does not contain a usable candidate; all three are additions.** Not a preference: no glyph in the list above carries a severity reading, and pressing an unrelated one into service (`x` means dismiss, `bars` means Transactions, the fallback circle means "unknown icon name") would create exactly the second-meaning collision this section forbids. Described in the house idiom so the paths can be drawn to spec; no path data is invented here.

| Severity | Glyph name | Description | Why |
|---|---|---|---|
| Note | `:asterisk` | Three strokes crossing at 12,12 — vertical plus two at ±60°, ~7px arms. | The typographic footnote mark: "a remark attaches to this figure". Reads at 14px with no interior detail, and cannot be confused with the ⓘ affordance. |
| Attention | `:alert_triangle` | Rounded-corner equilateral triangle, apex up, plus a centred vertical stroke and a dot below it. | Universal caution. The silhouette alone separates it from note and problem, so the shape channel survives at nav-icon size. |
| Problem | `:alert_octagon` | Regular octagon, flat side up, with the same interior stroke-and-dot. | Reads as "stop". Distinct outline from the triangle at 14px (flat top vs. point), and unlike a circle-with-X it does not collide with `:x`. |

**Why note is not an info circle:** ⓘ (the literal character, in use at eight call sites — `portfolio_live.ex:751/762/776/1077`, `securities_live.ex:993/1147`, `tax_live.ex:369`, `transaction_management_live.ex:199`, `view_switcher.ex:121`) is the metric-**definition** affordance. A note-severity data note states a fact about *this data*, which UX-DR11 explicitly separates from a definition. One mark for both jobs is the funnel problem again.

**Also missing, flagged not solved here:** the stale-data rule (EXPERIENCE State Patterns) requires a clock glyph, and the set has none. It rides the same icon-set story. *(Closed 2026-09-15 by #789: `:clock` — a circle with hour and minute strokes — is in `icon_paths/1`; the value-cell marker uses `:alert_triangle` per the 2026-09-12 amendment.)*

**Naming collision resolved (2026-08-05, designer): the funnel keeps "filter"; "Views" takes `:bookmark`.** `:filter` is the funnel (`app_shell.ex:488-489`), used for the sidebar "Views" entry (`nav_groups/0`) and for the securities toolbar filter. A funnel means "narrow this list down" to essentially every user, and the toolbar is the literal case, so it keeps the glyph. The sidebar's Views entry takes `:bookmark` — an existing, otherwise unused glyph whose meaning ("a saved, named selection") is what a view is. No addition needed for this half.

### Period control *(appearance of UX-DR16 class 2; the vocabulary and per-surface subsets are in EXPERIENCE.md)*

{components.period-control}. One appearance — the segmented group — and one token vocabulary app-wide: **1M · 3M · 6M · YTD · 1Y · 3Y · 5Y · Max**. Each surface declares which subset it offers; no surface invents a token outside the set. "Custom range…" is a disclosure, not permanent chrome, and its date fields are {components.native-control}. This retires four patterns, two divergent token sets (`Performance.periods()` = `ytd 1y 3y 5y max`; `securities_live.ex:35` `@ranges` = `1M 3M 6M YTD 1Y 3Y 5Y MAX`) and the four bare `type="date"` inputs that sit *inside period controls* (`portfolio_live.ex:853`/`:860`, `securities_live.ex:534`/`:541`). The other seven date inputs in the app are UX-DR19 work, not period-control work.

**The labels are the vocabulary in the reader's language** *(Sprint 18 U5, issue 1033, H7.3)*: a token's label is its gettext — German "1M 3M 6M YTD 1J 3J 5J Max", English "1M 3M 6M YTD 1Y 3Y 5Y Max" — while the URL and the event value stay the code. On the security detail one label function (`range_label/1`) serves the Chart tab's buttons and the Quotes tab's basis line that points at them ("Zeitraum 1J · wie im Diagramm"), so the line and the button never disagree.

### Data as table — one disclosure *(UX-DR10 appearance; rule defined in EXPERIENCE.md)*

{components.disclosure}, mandatory under every chart surface (UX-DR10), same control, same label — **"Data as table"**, decided 2026-08-05 (designer); it names the thing rather than instructing the reader — same styling — rendered as a quiet text control rather than the raw browser triangle, with a purpose line of at most one sentence so it is visible why it exists. De-emphasised, not deleted: it is the accessibility fallback that lets the 9px chart axis stand.

**Census, counted directly in `lib/portfolixir_web/live/` on 2026-08-05. The earlier "three surfaces carry it, three labels, two carry none" was wrong in all three numbers; it came from the decision log's unverified survey row ("on 3 of 5 chart surfaces, 3 different summary labels") and was inherited into three places in these documents.** What is actually there:

| Chart rendering | Where | Disclosure | Label |
|---|---|---|---|
| Wealth performance chart | `portfolio_live.ex:1700` (shared `SecurityChart.chart`) | yes, `:1709` | "Show data as table" — **changes** |
| Allocation sunburst | `portfolio_live.ex:1790-1819` | **none** | — |
| Securities detail price chart | `securities_live.ex:630` (shared `SecurityChart.chart`) | **none** | — |
| Snapshots comparison | `snapshots_live.ex:440-472` (hand-rolled two-polyline SVG) | yes, `:489` | "Data as table" — kept, and the wording of record |
| Income annual bars | `income_live.ex:108-146` (`#income-chart`) | **none** | — |
| Income per-month bars | `income_live.ex:203-228` (`#income-month-chart`) | **none** | — |

**Six chart renderings across five surfaces. Two disclosures, therefore two labels, not three. Four renderings carry none** — the sunburst, the securities detail chart, and *both* income bar charts. `income_live.ex` contains no `<summary>` element at all.

Two consequences the earlier count hid:

- **The income surface is in scope for UX-DR10 and was omitted** — the one surface Lane B is fixing this sprint. Its two `data-table` blocks (`income_live.ex:148`, `:230`) sit adjacent to the charts and the module comments claim they satisfy UX-DR10 by adjacency. Adjacency is not the disclosure: UX-DR10 requires *one uniform control with a stated purpose*, and an unmarked sibling table gives a reader no way to know it is the chart's data. The existing tables become the disclosure body; they are not deleted.
- **Both income charts need one**, not one between them. The per-month chart is a different dataset from the annual chart.

### Value slot *(UX-DR20 appearance; the state definitions are in EXPERIENCE.md)*

{components.value-slot}. Four states, four appearances:

| State | Meaning | Rule |
|---|---|---|
| Pending | value unknown, query in flight, lasts seconds | must not look like not-computable, and must not *read* as current — the number on screen is the last known one, not the answer |
| Settling | value known, ~600ms count-up running — only from one received figure to the next (#1169, pick N1 B) | must be visibly not-yet-final while it runs; under `reduce` it does not run and does not exist |
| Final | value is the value | the reference appearance |
| Not-computable | there is no value to show | quiet, muted, not at value weight |

Today `…` (pending) and `—` (not-computable) are both bold at value size on the same KPI row (`portfolio_live.ex:715-780`) — "still loading" and "cannot be computed" are indistinguishable, and both are also indistinguishable from an error. Separating them is the point of the loading-affordance work.

The slot reserves its final footprint in every state, so nothing reflows when a value lands, and uses tabular numerals throughout including mid-count.

**Pending — last known value, dimmed** (owner pick 2026-08-05, option P2 in [.working/loading-affordances.html](.working/loading-affordances.html)). The previous value stays in place at {colors.text-muted}, accompanied by the recomputing cue below and the date it was computed. A magnitude is visible while the server works, instead of a void.

**The pick is kept and made safe for readers who never receive the colour step (2026-08-05, accessibility pass — the one critical finding of that review).** P2 is better than a bare `…` for a sighted reader and strictly worse for everyone else if staleness rides on hue: a screen reader, a braille line and a forced-colors user would each be handed a plain, authoritative number that is **not the current number**, where `…` at least could not be mistaken for data. Replacing a void with a false figure is not an improvement on a money surface. Three bindings make the state carry itself, and all three are in {components.value-slot}:

1. **Programmatic** — the slot carries `aria-busy="true"` for the whole pending state and `false` from the moment the final value is assigned ({components.value-slot}`.state-exposure`). It is never wrapped in an `aria-live` region; announcement is one polite region per surface (EXPERIENCE.md → State Patterns).
2. **Textual** — a real-text staleness marker sits inside the slot **before the digits in document order**, so any linear read hits the qualifier before the number ({components.value-slot}`.stale-marker`). `.visually-hidden` is allowed; a `::before` content string, a `title` attribute and a tooltip are not — none of the three is text the accessibility tree can be relied on to expose, and the whole point is that this text is the load-bearing channel.
3. **Forced colors** — the distinction survives `forced-colors: active`, where the {colors.text-muted} step disappears entirely ({components.value-slot}`.forced-colors`). Pending must survive; settling need not, because a settling value is already the right value.

Where no prior value exists — first load, a newly created account — the slot falls back to {components.value-slot}`.pending-fallback`: a static muted placeholder at the value's own footprint, never the shipped 220px block, carrying the same `aria-busy` and the same cue with the word "computing". **The shimmer over it is dressing and is the only part gated behind `prefers-reduced-motion: no-preference`.** Gating the whole fallback — as the earlier draft did — left first load under `reduce` with no specified appearance at all, an empty slot indistinguishable from "not computable", and contradicted the Accessibility Floor's own "replaced by a non-animated cue, never removed". Substance is never gated; only dressing is.

#### The recomputing cue — anatomy *(specified 2026-08-05; it was named five times across both spines and defined in neither)*

{components.recomputing-cue} is the operative element of the pending treatment: without it, a dimmed number is just a dim number. One line, directly under the value, **inside the slot's reserved footprint** so nothing reflows when the real value lands:

```
⟳ Last known 2026-08-04 · recomputing
```

- **Glyph:** the shipped `.spinner` ring (app.css:4706-4716) — `0.8em` square, `2px solid currentColor` border with a transparent top segment, `border-radius: 999px`, `margin-right: 0.4em`, `vertical-align: -0.1em`. It is deliberately **not a new icon**: the three severity glyphs and the stale-data clock are additions that wait on an icon-set story, and the cue must not wait with them.
- **Word:** mandatory and load-bearing — "recomputing" (de: "wird neu berechnet"), or "computing" (de: "wird berechnet") in the no-prior-value fallback, where there is nothing to *re*-compute. The glyph may be missed; the word may not. Glyph + word + {colors.text-muted} is three channels, so UX-DR7 holds with both the animation and the colour removed — which is what makes the cue the carrier that survives `forced-colors: active`.
- **Basis:** the as-of date of the value being shown, in the same line, before the word. A dimmed number without its date asserts a magnitude with no vintage.
- **Semantics:** the whole cue is real DOM text and is never `aria-hidden` — it is the sentence that makes the dimmed number honest. The ring is drawn with a border rather than as a character, so it needs no `aria-hidden` and it survives forced colors. The cue never announces on its own: the slot sits outside every `aria-live` region and one polite region per surface announces the transition (EXPERIENCE.md → State Patterns, item 4).
- **Type and colour:** {typography.stat-label} on stat cards, {typography.table-cell} in tables; {colors.text-muted} in both. Never {colors.text-subtle} — the cue is content, and {colors.text-subtle} is barred from content.
- **Reduced motion:** the ring stops and renders as a *complete* ring at 0.5 opacity (`app.css:4724-4730`, already shipped for `.spinner`). Nothing is removed. This is the one place where the "gate all animation behind `no-preference`" form is deliberately not used: the ring must survive `reduce` as a static shape, so it animates by default and is cancelled under `reduce`. The outcome is the rule's outcome; the mechanism differs and that is intentional.
- **Never ⓘ.** ⓘ is the metric-**definition** affordance at eight call sites (`portfolio_live.ex:751/762/776/1077`, `securities_live.ex:993/1147`, `tax_live.ex:369`, `transaction_management_live.ex:199`, `view_switcher.ex:121`). Never `:refresh_cw` either — that glyph already means "sync prices now" (`securities_live.ex:178`, `row_context_menu.ex:52` and `:102`), and a second meaning for a glyph in the vocabulary is banned.

**Relation to the loading verb strings.** The cue **replaces** them; it does not accompany them. Every string enumerated in EXPERIENCE.md → Alignment inventory → UX-DR20 either becomes this cue (when a value is recomputing) or becomes the busy state on its own trigger (when an action is running) — no surface keeps a free-standing verb of its own. The one string the build already gets right is `dashboard_live.ex`'s stale-TTWROR line, which ends "Recomputing." beside a "Loading…" heading; the heading is what goes.

**Settling — accent bar under the number** (owner pick 2026-08-05, option S1 in [.working/loading-affordances.html](.working/loading-affordances.html); S2 "shimmer" and S3 "marker" were the rejected alternatives). Digits render at {colors.text-muted} while a 2px bar in the active accent grows beneath them from zero to the slot's full width over the count. On settle the digits snap to full colour and the bar fades out. Progress is stated rather than implied, and the ornament sits outside the digits so no glyph is ever repainted — the failure mode is a missing bar, never an unreadable number.

Both states carry information about whether a number can be trusted yet — but not the same amount of it, and the earlier blanket sentence ("the animation drops but the indication remains — dimmed digits and a static bar at rest") was **wrong for settling and is withdrawn**. The two spines contradicted each other on exactly this point; this is the reconciliation, and the same two sentences appear verbatim in EXPERIENCE.md → State Patterns:

> Under `prefers-reduced-motion: reduce` the **settling** state does not occur: the final value renders at full colour immediately, with no bar and no dimming. Only **pending** keeps a non-animated cue, because only pending has a value that is genuinely unknown.

The reason is not symmetry but honesty. Settling is by definition the state in which the final value is *already known* and the count-up is cosmetic; keeping dimmed digits and a resting bar under `reduce` would paint a permanent "not final" cue onto a number that is final, telling reduced-motion users indefinitely not to trust a correct figure. The Accessibility Floor's carve-out — "loading indication is information, not polish" — belongs to pending, which has nothing to show, and does not transfer.

**Progressive chart fill — sequential sweep** (owner pick 2026-08-05, option F1 in [.working/loading-affordances.html](.working/loading-affordances.html); F2 "rings resolve inward-out" and F3 "fade-in-place" were the rejected alternatives). Segments appear clockwise, one after another, as the chart builds.

**Corrected 2026-08-05 after the design-critic pass — this is decoration, not progress.** The pick was framed as segments appearing "as their values arrive". They do not arrive separately: allocation is computed in a single `start_async(:allocation)` and lands as one result, so every segment's value is known before the first frame draws. A sweep therefore reveals a finished dataset in an arbitrary order; it reports nothing.

That is allowed — Motion is polish, and polish may decorate the arrival of state. But it must not be *described* as progress, and it must not do what this document forbids the digits from doing:

- The final geometry is computed before the first frame. Every segment occupies its final angle from the start; the sweep animates **opacity or saturation only, never the arc**. A chart must never render a proportion it does not have, and unlike the settling digits — which count toward a value that is genuinely already known — a moving arc would assert a share that is simply false.
- The legend does not settle before the geometry does, so no label ever names a segment whose share is still changing.
- Under `prefers-reduced-motion` the finished chart appears at once, with no cue — there is no information to preserve, precisely because the sweep carries none.

If per-segment streaming is ever built, this entry is revisited: at that point the sweep would carry information and would inherit the pending/settling rules above rather than the polish rules.

### Native controls *(UX-DR19 appearance; rule defined in EXPERIENCE.md)*

{components.native-control}. Date inputs, selects, `<details>` summaries and checkboxes get defined appearances instead of browser defaults. This is where the "unfinished" impression concentrates: on the six UAT screens one date input, three selects, three `<details>` and one checkbox render in browser default beside carefully styled pills and segmented controls.

**Those four numbers describe the screenshots, not the codebase, and a story cut from them would under-scope by an order of magnitude.** Counted app-wide on 2026-08-05: **11** `type="date"` inputs, **29** `<select>` elements, **25** `<details>` elements and **13** `type="checkbox"` inputs. Per-file line numbers are in EXPERIENCE.md → Alignment inventory → UX-DR19.

Precisely: app.css already styles the *container* — `input, select, textarea` share {components.input} — but not the *internals*. The select keeps the native chevron and native option list; `<details>` keeps the native triangle wherever the summary has no class; the checkbox has an accent colour but no defined mark. And `<input type="date">` renders `MM/DD/YYYY` ~~in an otherwise fully ISO product. **Dates render ISO in inputs as well as in displays.**~~ beside ISO date fields. *Amended 2026-10-07 (Sprint 19 PR γ U3; UX-DR19 as amended 2026-10-03):* **dates render ISO in inputs; a date the page only shows follows its language** (`Format.date`: DD.MM.YYYY in German, ISO in English) — Amendment 2026-10-07 → Displayed dates and the chart axes.

**Resolved 2026-08-10 (issue 641, Sprint 5):** no browser renders ISO in `type="date"`, so the date input is the one native control that is *replaced* rather than styled — an ISO text input (`YYYY-MM-DD` placeholder, pattern, maxlength 10; no `inputmode="numeric"`, whose iOS keypad has no dash) with live `:invalid` marking. The wire format is unchanged. The native calendar picker is given up for format consistency — a deliberate trade, pinned by `test/invariants/iso_date_input_test.exs`. Selects, `<details>` and checkboxes stay native-styled work.

The checkbox is one control: box and label sit on one line, the label is the hit target, and the pair is spaced on the scale. The classification form's broken checkbox stack — a bare box alone on a line with its label underneath, running into the next field's label — is the failure this rule prevents.

### Numeric inputs — one rule for every decimal field *(issue 869, Sprint 16; board `ux-design-2026-09-24/05-numeric-inputs`, before/after)*

Every text input with `inputmode="decimal"` shows and reads its figure through
**one helper**, `PortfolixirWeb.DecimalInput`, and carries `class="num"`. Twelve
places in five surfaces use it: the booking drawer (quantity, price, fees,
taxes), its settlement block (amount, rate), the rule dialog (line, from, to),
Tax (the statement's figures, the amount of a Freistellungsauftrag) and the
set-balance dialog on Accounts & depots.

- **Shown in the page's locale, never grouped.** A German page shows a decimal
  comma (`1664,40`), an English page a point. The helper swaps the separator and
  nothing else: the caller owns the digits — a derived settlement amount keeps two
  places, a derived rate is rounded to six and trimmed, and a stored figure opens
  with its trailing zeros dropped (`45,6`, `12000`) and every other digit as
  stored. **Money fields are not padded** (the board's open point, decided here):
  a field is for editing, and a trailing zero carries nothing. **One exception,
  so a field never changes its form mid-edit: a field the drawer derives opens
  in the form its derivation writes.** The settlement amount opens at two places
  (`1664,40`, as a typed rate derives it), padded but never rounded — a stored
  `1664,4035` keeps its places; the rate needs nothing, since its derivation
  trims too (review round, 2026-09-25). What the operator typed renders back
  exactly as typed — a refusal never rewrites `2,5` into `2.5`.
- **No thousands separator in a field, ever.** Tables and running text keep
  grouping (`Format.decimal/3`, `1.664,40`): a figure there is read, not edited
  and read back. A field's value *is* read back, and a grouped `1.664` would
  return as 1.664.
- **Read strictly, never guessed.** The page's own separator is always the
  decimal separator. The other language's separator is one too — a German page
  accepts a typed `45.60`, an English page a pasted `45,60` — **unless the figure
  has the shape of a thousands group** (`1.664` on a German page, `1,664` on an
  English one): that figure reads two ways and is refused on its field with
  "is ambiguous: enter it without a thousands separator" /
  "ist mehrdeutig: ohne Tausendertrennzeichen eingeben". A figure with two
  separators (`1.664,40`) is refused the same way, and so is one grouped in
  threes with a space, a no-break, narrow no-break or thin space, or an
  apostrophe (`1 664,40`, `1'664.40` — the way a bank page or a PDF prints
  it), so the field names the fix rather than a bare "is invalid" (review
  round, 2026-09-25). An exponent, `NaN`, any other inner space or a trailing
  separator is invalid. A refused figure saves nothing.
- **A refusal does not reshape its row.** A label stacks its caption and
  control from the top (`label { align-content: start }`), so the error under
  one field of a paired row (quantity · price) leaves the other field at its
  own height; the grid row still grows, the neighbour's control does not
  (review round, 2026-09-25).
- **`input.num` joins the generic `.num` rule** — right-aligned, tabular
  numerals — which sits last in `app.css`, so it outranks the bare `input` rule by
  specificity and any scoped `… input` rule of equal specificity by source order.
  A more specific rule still wins (`.soll-table input[type="number"]`); none sets
  the alignment or the numerals against it today. An amount and a rate typed one
  under the other end on one edge, as they will in their column.
- **Out of the rule: browser number inputs** (`type="number"`: the plan editor's
  weights, the fixed-rate benchmark, the tax year, the split ratio, and the
  securities filter popover's value field, whose type follows the filtered
  field — `number` for a decimal or integer field; none of those is filterable
  today, so the popover renders none yet). Their
  `value` must carry a point whatever the page's language, and the browser draws
  their digits; the plan editor's are already right-aligned
  (`.soll-table input[type="number"]`).
- **Dates are not part of it.** A date field is the ISO text input of UX-DR19
  above (`YYYY-MM-DD` in every locale), and the date in the settlement
  block's source hint is fixed by the Amendment 2026-09-24 below (in the
  page's language since 2026-10-07); #869's two date bullets close as
  spec-conformant.

Pinned by `decimal_input_test.exs` (the rule, both locales, the ambiguous
shapes), `test/invariants/decimal_input_test.exs` (every decimal text input
carries `num`; no second comma rule in the web layer) and
`design_conformance_css_test.exs` (`input.num`).

### Inventory (as built)

- **App shell** (`.app-shell`) — fixed sidebar with grouped nav (`.nav-group`, uppercase group heads, icon + label rows), active link per {components.selected-nav}. The Classifications group is **one static entry** (`nav_groups/0`, `app_shell.ex:266-294`); the per-tree list and its `+` affordance live on `/classifications` itself — corrected 2026-08-05 against the build, per ADR-0024 (a tree is an entity, not a task). The sidebar background is viewport-height rather than page-height, leaving a cut edge on long pages — a defect. Nav entries follow ADR-0024: navigation reflects user tasks, not the storage model; a new entity does not get a sidebar entry by default.
- **Top bar** (`.topbar`) — burger toggle, brand, page title + subtitle, then theme menu, accent menu, EN/DE locale switcher (pill text ≥ 11px, pinned by the spacing-scale test).
- **Area tabs** (`.area-tabs`, `.detail-pane-tabs`) — the Wealth areas are Holdings · Allocation & targets · Cash flow · Snapshots · Tax; Cash flow's second level is Income · Realized gains · Deposits & withdrawals · Costs. Both levels per {components.selected-nav}.
- **Stat card** (`.stat`) — {components.stat-card}: three-color gradient hairline, uppercase label, 30px value in {colors.text}. Signed values take semantic colour, not the accent; no value takes the accent (Colors → the number colours, rule C). Two tiers on the Wealth band since issue 797 — `.stat--lead` and `.stat--compact`, the currency as `.value-suffix`, a card's second figure as `.stat__sub` (Components → KPI band — two tiers).
- **Hero** — **retired 2026-08-05.** {components.hero} was specified for the four-metric-card Overview of the superseded UX-DR2. That rule now follows the build (EXPERIENCE.md UX-DR2): the Overview is value + change, "Off target" (UX-DR21), and data quality — plus the four-cell KPI strip since UX-DR2's 2026-09-14 amendment — and no hero component was ever built. The anatomy stays in the frontmatter as a record, unreferenced by any surface. [mockups/key-dashboard.html](mockups/key-dashboard.html) is downstream of the superseded rule and is **stale** — it illustrates a composition this document no longer specifies. Re-render or retire it before the mock is used as a reference again. (The spines-win-on-conflict clause is stated once, in EXPERIENCE.md → IA; it is not repeated here.)
- **"Needs attention" card** (`#dashboard-attention`) — {components.needs-attention-card}: heading, basis line, up to five drift rows, each a link into Wealth → Allocation & targets. The basis line ships in full (`data-role="attention-basis"` names the view, the plan and the tree beside the threshold clause, issue 673); since issue 798 each row also carries the decorative `.drift-bar` (Components → Drift bars). The empty case is a plain muted line (`data-role="all-clear"`), which is correct and stays.
- **Overview data quality** (`#dashboard-data-quality`) — {components.data-quality-line}: one line, only when N > 0, no all-clear badge, remedy link pre-filtered. Built as specified since issue 688 (re-verified 2026-09-15, issue 798); see Components → Data quality.
- **Wealth data quality** (`#portfolio-data-quality`) — one `AppShell.data_note` per finding at its own severity, in one status region `[data-role="dq-notes"]` that stacks them `--space-2` apart (issue 792; the gap since #1055); the unvalued-cash note names each account with its native balance (Components → Data quality).
- **Inline results** — {components.inline-result}: in-flow feedback beside its trigger, reusing the data-note severities, no timer. Replaces `.status-toast` and the `AutoDismissToast` hook (issue #566).
- **Connection state** — {components.connection-state}: one band under the top bar for a lost or reconnecting LiveView socket. Nothing is built and nothing is styled; LiveView 1.2.8 already applies the classes.
- **Tax budget meter** — {components.budget-meter}: track, accent fill, remaining amount, as-of basis line. Explicitly no threshold colouring.
- **Panel** (`.panel`) — generic elevated container, {components.panel}.
- **Data tables** (`.data-table`, `.detail-*-table`, `.drift-table`, `.cash-table`, `.soll-table`) — {components.data-table}. One header treatment: {typography.table-head} on {colors.bg-muted}; the sentence-case-no-rules variant is retired. Numeric columns are right-aligned with tabular numerals. *Shipped 2026-09-23 (Sprint 14, issue 833, board `ux-design-2026-09-20/04-num-and-focus`):* one generic rule — `th.num, td.num, .data-table thead th.num` — backs `class="num"` in every table, so income's money cells and the two Sprint 13 tables no longer carry the class with nothing behind it. It sits last in `app.css` on purpose: several tables reset `th, td` to `text-align: left` at the specificity of `th.num`, and only source order wins that tie; the third selector lifts the header over `.data-table thead th`. The per-table `.num` rules predate it and agree with it. Pinned by `design_conformance_css_test.exs`.
- **Charts** — one shared component (`security_chart.ex`, ADR-0022) used at two call sites (`portfolio_live.ex:1700`, `securities_live.ex:630`), plus **four** hand-rolled implementations still in the build: the allocation sunburst (`portfolio_live.ex:1790`), the snapshot two-polyline comparison (`snapshots_live.ex:440`), and the Income surface's **two** separate bar charts (`income_live.ex:108` annual, `:203` per-month). {components.chart-frame}: accent quote line (1.6px) over the 0.14-opacity accent fill, moving-average overlays, cost-basis line, **buy/sell markers that must be shape-coded and are not** (▲ buy {colors.tx-buy}, ▼ sell {colors.tx-sell} is the requirement; `security_chart.ex:129-136` renders one `<circle r="4">` for both types and `app.css:3126-3132` changes only `fill`, so the built markers are hue-only — issue #645, filed under Colors → Violations), mono axis text, crosshair + {components.chart-tooltip} via the `ChartCrosshair` hook. New chart work uses the shared component; the snapshot comparison inherits its axes, crosshair and data-as-table disclosure when it moves over — but not a period control, whose domain is fixed by the snapshot's as-of date.
- **Allocation visuals** — donut and sunburst SVGs with legends (`.donut`, `.sunburst-seg`), drift tables with category swatches, display-only rebalancing hints (`.rebalance-hint`, ADR-0023 — an annotation, never an action).
- **Tax budget** (`.tax-budget`) — {components.budget-meter}: allowance-order utilization per institution as a fill level with the remaining amount and its as-of date, **no threshold colouring**; recorded statements below as a list, each carrying its consistency finding as a {components.data-note} severity. Entry forms behind a disclosure; the permanent prose paragraphs become ⓘ tooltips (enumerated in EXPERIENCE.md → Alignment inventory → UX-DR11).
  - **Who wrote a row** *(amended 2026-10-29, Sprint 21 board `mockups/ux-design-2026-10-27/03-author-marks` ② and ③, pick Q3 = A; security review K12, T-16)*: rule versions' author mark (`[data-role="tax-author"]`: "Agent" after a middle dot, the line's muted text, a `.visually-hidden` lead, no badge, no colour, only at the exception). The statement head's last words: the operator recorded it and nobody else changed it — "recorded manually" / "manuell erfasst" (unchanged); the agent recorded it — "recorded · Agent" / "erfasst · Agent", lead "Recorded by:" / "Erfasst von:", also when the operator corrected it later; the operator recorded it and the agent corrected it last — "recorded manually · corrected · Agent" / "manuell erfasst · korrigiert · Agent", lead "Last corrected by:" / "Zuletzt korrigiert von:"; a PDF import's words unchanged. The allowance-order list: "Bank B · Agent", lead "Allowance order by:" / "Freistellungsauftrag von:"; the closed disclosure's summary, a comma-like list, takes the basis line's form: "Bank B 400,00 (Agent)". The basis line: "(Agent)" right after each institution whose counted statement the agent recorded or corrected last, joined to it by a no-break space, lead "Statement by:" / "Abrechnung von:" — "… · Bank A, Bank B (Agent), Bank C (Agent)". The operator's own rows carry no word.
- **Forms** — stacked label-over-input grids ({components.input}); buttons are quiet elevated rectangles ({components.button}) with `.button-primary` / `.button-danger` variants. **One primary action treatment:** solid filled button; the outline button is the secondary; invisible grey inline text is not an action treatment. *(2026-10-31; issue 1181, board `mockups/ux-design-2026-10-09/07-imports` ⑨:)* `.button-secondary` **is** that outline secondary — `.button-ghost`'s twin in `app.css` (the shape list, the transparent fill with the border and the text colour, the hover), declared before `.button`, so `button button-secondary` (Tax's "Abbrechen") keeps `.button`'s size and changes only its colour; a link carrying it (`a.button-secondary`, the import done page's "View transactions") is an inline-flex box centred on its text, at least 34 px tall, level with the primary beside it. Risk's "New rule" takes it as it is. The Tax-page rule that made the class a muted text colour is retired; the focus ring's list and its test stay. Flips by comment to "retire the class, use `.button-ghost`". Forms sit behind disclosure, not in the primary sightline. Per-account actions live in their row: **the global cash-balance form is `form.inline-form.balance-form` on Wealth — Holdings (`portfolio_live.ex:1509-1531`), not on Accounts & depots** — see EXPERIENCE.md → Component Patterns → Cash accounts for what moves where.
- **Feedback** — {components.data-note} replaces `.alert-error` / `.alert-success` / `.alert-warning` / `.alert-info` / `.hint` / the dq chips. `.empty-state` wells stay. {components.inline-result} replaces toasts (`.status-toast` and the `AutoDismissToast` hook, issue #566).
- **Overlays** — `.modal` + backdrop, `.popover` for column pickers and filters, `.row-context-menu` (kebab menu, bottom sheet under 720px). **The requirement is a native `<dialog>` opened with `showModal()`, focus-trapped and inert-backed (UX-DR9).** *Built, and this bullet is the record of it (corrected 2026-09-15, Sprint 12):* `lib/portfolixir_web/` now contains **nine** `<dialog>` elements and **zero** `aria-modal` attributes. Every modal runs on the `ModalDialog` hook, so the focus trap, the inert backdrop and Esc come from the platform; the securities detail `<aside class="detail-pane">` carries no modality attribute at all (issue #646), which is what the original correction asked for. The two bottom sheets issues 800 and 803 added — the securities filter sheet and the booking drawer — are the same `<dialog>`, the drawer opened non-modally above 720 px through `data-sheet-below` so the history behind it stays readable. The reason the original diagnosis gave still binds: `aria-modal="true"` without containment is worse than omitting it, because the screen reader confines its virtual cursor to the dialog while `Tab` keeps walking the page behind it.
  **Column pickers take `.popover`, at every level (decided 2026-09-23, Sprint 14 plan D-4, pick E3; board `ux-design-2026-09-20/03-column-picker`; issue #835).** The treatment is the one `PortfolixirWeb.Securities.ColumnPicker` implements: `.popover.column-picker` with `role="dialog"` and an `aria-label`, a `.popover-head` heading, and the columns grouped in `<fieldset>`/`<legend>` — at fourteen columns a flat list is a search task, and the grouping is the difference that matters. There is **no** section-level/toolbar-level split: a picker is a popover whether it sits on a toolbar or at the head of a section. The two `<details>` pickers with a flat checkbox list — the transaction history's `#tx-column-picker` and Wealth Positions' `#holdings-column-picker` — are the **non-conforming side**, recorded here as drift rather than as a second sanctioned treatment; the spec was deliberately not amended to match them, because under ADR-0038 the spec is what the design-critic review holds work against, and amending it because two surfaces diverged would invert that. Their convergence is filed as its own issue and built later: it needs the component moved out of the `Securities` namespace into a shared one first, and two surfaces rebuilt on it. Until it lands, a new column picker is built on `.popover`, never on `<details>`. **Built (issue 850, Sprint 15):** `PortfolixirWeb.ColumnPicker` is the one component — `picker/1` renders the popover from `[{legend, [{value, label}]}]` groups, `toggle/1` the labelled trigger (columns glyph plus the word, `aria-expanded`; open, it carries the board's accent state — accent border and text, bold — as `.is-active`); the popover closes from its × and on Escape, and closing returns the focus to the toggle. All three pickers render it: securities (icon trigger on its toolbar), the transaction history (a toggle bar right-aligned above the table, groups Booking · Amounts · Other) and Wealth Positions (the toggle in the section head, which the `<details>` could not use because opening it re-centred the heading; groups Position · Identifiers · Valuation). A test fails the build on a `<details>` column picker anywhere in the web layer.
  **A dialog's own footer takes the body's padding (amended 2026-10-31, issue 1138; Sprint 21 board `mockups/ux-design-2026-10-09/08-shared-copy`).** A `.modal-footer` that is the dialog's own child — a sibling of `.modal-body`, as in the Manage-logo dialog and the two "cannot delete" dialogs — takes the body's 18 px as `padding: 0 18px 18px` (`.modal > .modal-footer:not(.modal-footer--band)`), so its last button no longer sits flush with the dialog's right and bottom edges and the dialog's `overflow-y: auto` no longer cuts its 2 px focus ring; the dialog grows by 18 px. A band footer (`.modal-footer--band`) keeps its own `12px 18px`. The blocked-delete dialogs' scoped rule (F27) is gone: one rule for every dialog.
  **Every picker's panel hides with its toggle under 560 px** (issue 1151, Sprint 21, board `ux-design-2026-10-09/02-securities`, rule ⑤): the rows below that width are a fixed composition, so a panel opened on a wider window must not stay open over them with its toggle gone. The three are the securities list's `#column-picker` (beside `#toggle-column-popover`), the history's `#tx-column-picker` (inside `.column-picker-bar`, which hides whole) and Wealth's `#holdings-column-picker` (beside `#holdings-column-toggle`). The open state survives the resize, so widening the window shows the panel again.
- **Import surfaces** — drop zone, progress, stat cards, notes.
- **Drag-and-drop rows** (`.dnd-row`, `.dnd-dropzone`, classifications tree) — selection per {components.selected-row}.
- **Chips** — one chip: {components.chip}, a filled tag. The outline chip and the grey initial-avatar square are separate things wearing the chip's clothes; the avatar is a logo placeholder (`.security-logo--initial`) and reads as one.
- **Chart tooltip** ({components.chart-tooltip}) — the crosshair readout, mono type on {colors.bg} in a {rounded.sm} bordered box, positioned by the `ChartCrosshair` hook. One tooltip for every chart surface; a chart that invents its own readout is drift.
- **ⓘ tooltips** (`details.metric-tooltip`) — a native `<details>` whose `summary` is the ⓘ and whose `p[role="tooltip"]` holds the explanation (UX-DR11); pinned to a stat card's corner by default, in the text flow as `.metric-tooltip--inline`. The summary is a 1.25 rem circle, 1.75 rem under `pointer: coarse`. **The labelled pill** (`.metric-tooltip--labelled`, issue 790): a summary that carries a label beside the ⓘ — "ⓘ Kurs- & Währungsbeitrag" on the security's Trades and Holdings tabs, "ⓘ Bruttogewinn" over the sell form's FIFO lot preview ("Lots consumed by this sale") — grows with its text into a {rounded.full} pill (`width: auto`, `white-space: nowrap`). *Amended 2026-10-07 (issue 1059, Sprint 19 PR γ U2; board `mockups/ux-design-2026-10-04/04-trades`, rule ④):* all three pills keep that size under a coarse pointer too — `width: auto; height: auto` with the coarse circle's 1.75 rem as its minimum height, in the coarse block right after the circle's rule, which has the same specificity. Before, the circle rule won on a touch screen: the 189 px label overflowed a 28 px circle on both sides, and at the pane's left edge its first ~50 px fell off the screen. The coarse circle's 28 px stays below UX-DR6's 44 px floor; that is the floor's own repair, not this one. *Amended 2026-10-07 (Sprint 19 PR γ U5; board `mockups/ux-design-2026-10-04/04-trades`, found while drawing 3):* that repair is made — under `pointer: coarse` every ⓘ summary, circle and pill alike, carries a transparent ring (`::before`, `inset: -9px`, placed from the 26 px padding box inside the 1 px border), so its target is 44 px (26 + 2 × 9) while its picture stays the 28 px circle or the pill (Amendment 2026-10-07 — The touch, focus and colour floor, second pass). *Amended 2026-11-02 (Sprint 23 C1, the owner's report of 2026-11-02; no picture, so no board):* the ⓘ panels behave as one popover — at most one is open on a page. Opening an ⓘ, by pointer or keyboard, closes any other; a click or a tap anywhere but inside an open panel closes it, and one inside the panel (on its text or a link in it) leaves it open. The click-away neither cancels the click nor moves the focus: the click lands where it was aimed. Escape still closes the ⓘ and returns the focus to its summary (#1342). Two capture listeners on the document serve every `details.metric-tooltip`: `click` on a summary closes the other ⓘ before the native toggle opens this one (not on `toggle`, which runs as its own task, so a late toggle of an earlier ⓘ closed a newer one), and `pointerdown` is the click-away. Every ⓘ gets them, the view switcher's help included, with no id and no change at the call sites; pinned in Chromium by `test/browser/info_tips_click_away_test.exs`.
- **Buttons and inputs** ({components.button}, {components.input}) — the two base controls every other control inherits from: {colors.bg-elevated} on a 1px {colors.border}, {rounded.md}, {spacing.density-control} minimum height on desktop and {spacing.touch-target} under `pointer: coarse`. {components.native-control} inherits the input container; {components.selected-segment} inherits neither and is its own track.

## Do's and Don'ts

| Do | Don't |
|---|---|
| Solve each recurring job once, with the component named in this file | Invent a second treatment for a job this file already solves |
| Let exactly one accent variant be active; re-key everything interactive to it | Mix two accent variants on one surface (the stat hairline is the sole sanctioned exception) |
| Resolve the accent through `var(--color-accent)` | Hard-code `--color-accent-violet` in a rule that is not the violet definition |
| Keep gain/loss in {colors.positive}/{colors.danger}, independent of accent, at every row level | Colour money semantics with the brand accent, or colour only the total |
| Use one of the three selected-state classes | Add a sixth way to say "this is selected" |
| Reserve the metrics of any state that changes weight or adds an ornament | Bold on active and let the row shift 10–21px |
| Give every data message a severity, an icon and a word | Encode severity in colour alone, or in a bullet list |
| Style native controls — date, select, `<details>`, checkbox — to the language | Ship browser defaults beside custom controls |
| Render dates ISO in inputs, and a shown date in the page's language through `Format.date` (amended 2026-10-07) | Let the browser locale decide the input format, or print `Date.to_iso8601` where a date is only shown |
| Give every wide block its own `overflow-x` container and `min-width: 0` | Rely on the page to scroll — `.workspace-page` clips |
| Make pending, settling, final and not-computable four distinct appearances | Render "loading" and "cannot be computed" as two similar glyphs |
| Keep the 13px density base and weight-driven hierarchy | Inflate font sizes to fake hierarchy |
| Resolve every heading to h1/h2/h3 on the ramp | Write a bespoke heading size |
| Use the spacing scale for every margin, padding and gap | Reintroduce ad-hoc px or rem spacing |
| Tabular numerals + mono for data, Inter for prose — including mid-count-up | Proportional digits in money columns |
| Soft, large-blur shadows ({components.panel}) for elevation | Hard drop shadows, or any shadow inside a table |
| Define every new token in both themes | Light-only tokens ({colors.warning-soft} is the live example) |
| Give every control a visible 2px focus outline | `outline: none` with a background change as the substitute |
| Name every row kebab for its row — "Actions for Nordic Timber Holdings AB", a booking by kind, subject and date — through the one trigger, `AppShell.row_kebab/1` (issue 870) | Give every kebab on a page the same name, or draw a kebab of a surface's own |
| Grow interactive targets to ≥44px under `@media (pointer: coarse)` | Ship the 32–34px desktop density untouched to iPhone/iPad |
| Pair every semantic hue with a sign or shape (+/−, ▲/▼, glyph) | Encode gain/loss, buy/sell, staleness, value-slot state or note severity in hue alone |
| Carry every state in text, glyph or border as well as colour, so it survives `forced-colors: active` | Let a colour step be the only difference between pending, settling and final |
| Mark a stale value stale — `aria-busy` on the slot plus real text before the digits | Dim a number and treat the dimming as the marking |
| Solve a design problem with a component | Fall back to a paragraph of prose (UX-DR11) |

Note on the last two rows, both measured in the build.

**Focus, recounted 2026-08-05 and corrected again in the accessibility pass the same day.** Eight `outline: none` declarations exist in `app.css` (402, 627, 680, 758, 1393, 2057, 2126, 2163). They split into two classes, and the split is what a fix story needs.

**Six `:focus-visible` rules substitute a hover background for the indicator, covering eight controls** — one more than the previous count, which read the 623-629 selector list as the accent trigger alone when it names both triggers:

| Rule | Controls | Status |
|---|---|---|
| app.css:398-403 | `.nav-link` | needs the shared outline |
| app.css:620-629 | `.theme-menu-trigger` **and** `.accent-menu-trigger` | needs the shared outline — **the previously missed one**; the earlier citation started at 623 and so read the selector list as the accent trigger alone |
| app.css:673-681 | `.theme-choice` **and** `.accent-choice` | needs the shared outline |
| app.css:755-759 | `.locale-link` | needs the shared outline |
| app.css:2122-2127 | `.row-actions__kebab` | **shipped 2026-09-23** (Sprint 14, issue 834): the 2px accent outline at a 2px offset on `:focus-visible`, hover keeps the background |
| app.css:2160-2164 | `.row-context-menu__item` | **shipped 2026-09-23** (Sprint 14, issue 834): the 2px accent outline at a 2px offset on `:focus-visible`, hover keeps the background |

**Not one of the eight is justified in place.** A hover background is a hover treatment; reusing it for focus means focus and hover are indistinguishable and neither is guaranteed 3:1 against its container. The correction is one shared `:focus-visible` rule carrying the 2px accent outline, not eight reinstatements — and it must land with a `outline-offset` of at least 2px wherever the focused element's own fill is the accent ({components.selected-segment}`.option-active`, the active tab underline), or the outline abuts its own colour at 1:1.

**Two further rules set `outline: none` unconditionally, not only on `:focus-visible`** — strictly worse, because the control then has no focus indicator in any state:

- `.search-field input` (app.css:1389-1397) — *amended 2026-11-01 (the γ
  closing act, A-F6):* the field draws the 2 px accent ring on
  `:focus-within`, around its glyph and its input; the input keeps
  `outline: none`;
- `.securities-detail-splitter` (app.css:2050-2058) — which carries `tabindex="0"` and `role="separator"` (`securities_live.ex:348-356`), so it is a keyboard-operable control with no visible focus at all, and whose only focus signal today is its handle turning accent-coloured, which is colour-only and fails UX-DR7 as well.

**And four controls have no `:focus-visible` rule whatsoever** — `.segmented-control__option`, `.range-button`, `.chart-toggle`, `.period-buttons .button-mini` — falling back to the UA ring. Those four are exactly the classes {components.selected-segment} consolidates, so the aligned component arrives carrying the focus rule or the alignment story has silently made focus worse. *Amended 2026-10-07 (Sprint 19 PR γ U5, board `mockups/ux-design-2026-10-04/07-floor`):* `.range-button` draws the ring inset (`outline-offset: -2px`, its group clips) and `.chart-toggle` at the 2 px offset; so do the button family and `.icon-button` (Amendment 2026-10-07 — The touch, focus and colour floor, second pass). `.period-buttons .button-mini` still has none. `.area-tab` (app.css:4347-4350) and `.positions-toggle` (4376-4379) indicate focus by a text-colour change only, which is the same colour-only failure as the splitter.

And `input:focus` uses the 18%-opacity ring *as* the indicator rather than as decoration on top of a solid 2px outline — the commitment under Colors says the reverse.

**Prose is the default fallback for anything the design did not solve:** free-standing explanatory paragraphs across six screens, with the TTWROR explanation existing simultaneously as an ⓘ tooltip (`portfolio_live.ex:762`) and as a paragraph (`portfolio_live.ex:912-919`) on the same screen. UX-DR11 is not occasionally missed; prose is the habit. Each paragraph, with its file, region and the UX-DR11 outcome it resolves to, is enumerated in EXPERIENCE.md → Alignment inventory → UX-DR11.

## Motion *(UX-DR5 — defined here in full; summarised in EXPERIENCE.md's rule index)*

Promoted from a subsection of Do's and Don'ts on 2026-08-05: it now carries UX-DR5, the count-up mechanism ruling, the ninth-hook decision, the reduced-motion contract and half the settling anatomy — material two of the three loading decisions rest on, and a consumer looking for pending/settling anatomy should not have to find it under a Don't. The eight canonical sections above keep their order; this is a trailing section.

Motion is **polish only** — it decorates state arrival, it never encodes information (binding decision).

- **Chart build-in:** one-shot on load/data-change, ease-out. Perceived behavior: the performance line draws in from left to right, area fill fades up, bars grow from the baseline, headline numbers count up. Staggering (e.g. bars left→right) is allowed for texture but carries no meaning. Never looping, never replaying on scroll.
  **Duration per surface** (the earlier "~600ms–1.5s" was a range with no rule, so three surfaces would have picked three numbers): **600ms** for anything that animates alongside a settling value — the two `SecurityChart` surfaces and the income bars — so the chart and the count-up finish together and the surface settles once, not twice. **1.5s** only for the allocation sunburst's sequential sweep, which has no companion count-up and whose whole purpose is texture. No third duration.
- **Count-up is visibly not-final.** The 2026-08-05 owner ruling: a cosmetic count-up to the final value is wanted *provided it is evident the number is still counting*. That is the `settling` state of {components.value-slot} — no real partial values are ever streamed; the count starts only once the final value is known.
  **A first value is painted as it is; a count runs only from one received figure to the next** *(2026-10-31, issue 1169, Sprint 21 γ1; board `mockups/ux-design-2026-10-09/01-overview`, pick N1 B, the owner's pick of 2026-10-09, the plan's D-3)*. The hook starts from the target on its first value, so a page load paints the figure that exists and nothing counts from 0,00: no frame lies outside two figures the ledger produced. Pending is unchanged (the last known figure, dimmed, with its cue, or the skeleton). A later value received in place still counts, with the settling bar: on today's code that is Wealth re-valuing after the rate sync, since the Overview has no view or period control and Wealth's view switch is a full page load. The three slots keep the hook — the Overview's total and Wealth's "Gesamt inkl. Cash" and "Wertpapiere". This amends the ruling above, which counted from 0 on every first value.
- **Mechanism lane, line drawing and bars:** CSS `stroke-dasharray`/`stroke-dashoffset` for the line draw-in, `transform: scaleY()` from `transform-origin: bottom` for bar growth. No JS involved, no bundler required.
- **Mechanism lane, count-up — the CSS `@property` assumption is falsified.** The previous draft specified a pure-CSS counter. It cannot work: `counter()` renders an integer with no separators — `250000`, never `250.000,00`. Pure-CSS count-up and locale-formatted money are mutually exclusive, and money is always locale-formatted here. There is no CSS-only path to a counting money value.
  **Resolved 2026-08-05 (owner):** a ninth hand-written inline LiveView hook — `requestAnimationFrame` driving the count, `Intl.NumberFormat` formatting each frame. The repo already carries eight (`AutoDismissToast`, `ChartCrosshair`, `ClassificationDnD`, `ColumnPrefs`, `PPImportDrop`, `PositionedMenu`, `SecuritySplitPane`, `SunburstTooltip`), so this is existing practice: no bundler, no dependency, no architecture change. The hook also drives the settling accent bar, which is why the bar can state real progress rather than merely claim it. The alternative — dropping count-up on money — was considered and declined.
- **Micro-motion (as built, keep):** 140–180ms ease transitions on nav hover, sidebar collapse, and color shifts; a 0.7s spinner on loading tabs.
- **Reduced motion:** gate ALL animation behind `@media (prefers-reduced-motion: no-preference)` — the opt-in form, so reduced-motion users get the finished frame instantly. **One sanctioned exception:** an indicator that must survive `reduce` as a static shape animates by default and is cancelled under `@media (prefers-reduced-motion: reduce)`, because the opt-in form would remove the shape along with the motion. `.spinner` (app.css:4706-4730) is the shipped instance and is the mechanism {components.recomputing-cue} inherits. The rule's outcome — no motion under `reduce`, no information lost — is unchanged; only the form differs, and only where a static remnant is required.
  **Live defect, restated 2026-08-05 (issue #647): the build implements the opt-out form everywhere, and the earlier "the skeleton is the outlier, not the norm" described a compliance the stylesheet does not have.** `app.css` contains **zero** occurrences of `no-preference`. Every gate in the file is `@media (prefers-reduced-motion: reduce)` — four blocks, at 2522, 3017, 4649 and 4724 — plus the ungated `.section-skeleton` (`skeleton-shimmer 1.6s ease-in-out infinite`, app.css:4426-4437, on the dashboard and portfolio surfaces), which violates the reduced-motion rule and the no-looping-ambience rule below at the same time. The two forms are **not** equivalent: where the media feature is unsupported or unreported, `reduce` fails open and the animation runs, while `no-preference` fails safe. So four animations having a `reduce` fallback is the *sanctioned-exception* form (below) applied by default rather than by decision — correct for `.spinner`, which must survive `reduce` as a static ring, and wrong for the other three. Correction: every animation except a must-survive indicator moves to the `no-preference` gate; `.section-skeleton` gains a gate either way.
  **The count-up hook is not covered by any CSS gate at all**, because it is JS. It reads `matchMedia("(prefers-reduced-motion: reduce)")` before the first frame and subscribes to its `change` event; under `reduce` it assigns the final value directly and never enters the settling state (see {components.value-slot}`.settling`).
- **Never:** looping ambience, parallax, motion on every LiveView patch, animated layout shifts in tables.

## Amendment 2026-08-18 — appearance for the #707 engagement

The rules, the reasoning and the two new rule numbers (UX-DR21, UX-DR22) are in
`EXPERIENCE.md` → **Amendment 2026-08-18**. This section carries only what a
thing looks like, on the same split every component here follows.

### Filter chips — `{components.filter-chip}` *(D2)*

The common filters become one-tap chips above the securities table; the
Column/Operator/Value builder is demoted behind a **"More filters"** control.

**Inheritance, deliberately total: the chip IS `{components.selected-segment}`
with one changed affordance.** The view switcher's `.view-chip` already
establishes the pill in this language — radius `999px`, `{typography.control-label}`,
`{colors.bg-muted}` at rest, `{colors.accent-soft}` with `{colors.accent}` text
when active. A filter chip reuses all of it and changes exactly one thing: it is
a **toggle**, so it carries `aria-pressed` rather than `aria-current`, and its
active state must survive `forced-colors: active` on the border channel rather
than on the tint (UX-DR7). No new colour, no new radius, no new type size.

- **Rest:** `{colors.bg-muted}` fill, `{colors.text-muted}` label, 1px
  `{colors.border}`.
- **Active:** `{colors.accent-soft}` fill, `{colors.accent}` label, 1px
  `{colors.accent}` border. The border is what carries the state under forced
  colors; the tint is reinforcement.
- **Family chips** (Currency, Asset class) render their value in the label —
  "EUR", "Aktie" — never a bare family name with a hidden selection.
- **A builder condition on a boolean field** renders as "<field>: ja" /
  "<field>: nein" (en "<field>: yes" / "no"), for every boolean field
  (Stillgelegt, Benchmark, and any added later): the family chips' rule
  applied to a family with two values (issue 1104, Sprint 21, board
  `ux-design-2026-10-09/02-securities`, N6 A). The builder offers the same
  two words: a boolean field has no value input, so its operator select is
  the value, labelled "Wert", with the options "ja" and "nein". The stored
  filter stays `is_retired:is_false`.
- **Touch:** `{spacing.touch-target}` floor under `pointer: coarse` (UX-DR6),
  like every other chip family.
- **The row owns its scroller** (UX-DR15): horizontal overflow, scroll-snap, edge
  fade — the same mechanism as the tab row below, and for the same reason.
- **"More filters"** is a quiet text control at the end of the row, not a chip:
  it opens the existing builder popover and must not read as a tenth filter.
  It carries the funnel `:filter` glyph, which by the 2026-08-05 naming decision
  belongs to exactly this control.
- **Count:** when the builder holds conditions the chips cannot express, "More
  filters" carries a count badge, so demoting the builder never hides active
  state. A demoted control that hides state is a worse defect than the one this
  replaces.

### Plan sum: the remainder row and the retired pill *(D3)*

- **The `Σ-Konflikt` `<summary>` pill inside the category-name cell is retired.**
  A finding rendered inside a data cell is a category error: findings are
  `{components.data-note}` rows at one of three severities (UX-DR17). Over-100 %
  sums and position-vs-category conflicts render as a data note **above** the
  table, at `attention` and `problem` respectively.
- **The unallocated remainder is a table row**, not a warning: same row rhythm as
  a category row, label in `{colors.text-muted}` to mark it as derived rather
  than stated, its percentage in the same tabular-numeral slot as every other
  weight. It is the last row, and it is not selectable or editable — it is
  arithmetic.
- Under-100 % therefore has **no warning colour anywhere on the surface.** That
  is the visible half of ADR-0040: a deliberate choice must not render like a
  mistake.

*Built for the allocation's basis line and its Positions list by issue 875
(Sprint 16, board `ux-design-2026-09-24/09-allocation-positions`,
before/after):*

- **The Σ in the basis line** carries the warning colour only **above** 100 %
  (ADR-0040 §3, the overshoot the data note above the table names). A plan that
  allocates less gains the clause **"— drift against the allocated portion"**
  (de "— Abweichung gegen den verteilten Anteil") exactly when the payload's
  `drift_basis` is `allocated_portion` (ADR-0040 §2): the Σ in front of it *is*
  that portion, so the number is not repeated. A plan at 0 % on top with targets
  deeper in the tree keeps its own clause and no colour.
- **A rebalancing hint that rounds to nothing is not shown** — "Sell ≈ 0.00
  units" asks for nothing. The worklist's Drift cell shows the drift alone
  (since issue 911 the hint sits in that cell, under the figure) and the tree
  shows no hint; the drift stays, and the API keeps the unrounded quantity.
- **The hint's verb track is `max-content`** (`.rebalance-hint`), so "Verkauf"
  fits; the ≈, quantity and unit tracks keep their widths, the grid packs to the
  end, and the ≈ stays on one vertical line.
- **The cash row's category reads "—"**, never "Unassigned": cash has its own
  target and drift, and "Unassigned" names the tree's other row. A held security
  filed nowhere keeps the word.
- **Tree / Positions is the segmented group** (`.segmented-control`, UX-DR16
  class 2): the active option filled, the pair a real toggle to the eye and not
  only to `aria-pressed`.

### View switcher: prefix removed, manage control named *(D4)*

- The visible `View:` / `Ansicht:` prefix is **removed**. The group keeps its
  `aria-label`, so the accessible name is unchanged; the row's leading element
  becomes the first chip.
- `Manage…` / `Verwalten…` becomes **`Views`** with the `:settings` glyph, styled
  as a quiet link at the end of the row — not a button, because it navigates.
  **The ellipsis goes**: in this app's own convention a trailing ellipsis means
  "opens a dialog for further input", and this is a navigation to `/buckets`.

### Custom range: the disclosure keeps its shape, its contents change *(D5)*

`{components.period-control}`'s "Custom range" stays a disclosure. Inside it:

- a **labelled from/to pair** as `{components.native-control}`, ISO-formatted
  (UX-DR19), each with a real `<label>` — not two anonymous fields sharing one
  caption;
- **validation on the range itself** (`from` ≤ `to`), reported against the field
  that can fix it (UX-DR13), never as a silently empty chart;
- when applied, the segmented group gains a **custom chip** carrying the resolved
  dates in `{typography.control-label}`, in the same active treatment as a
  preset token. Today a custom range leaves the group with nothing selected, so
  the control cannot answer the only question it exists to answer.

*Amended by issue 801 (C5-A, 2026-09-15):* the disclosure keeps its shape and
its contents, but its body no longer sits in the flow — it is a popover on the
trigger (see "Custom range popover" below), so opening it moves neither the
section heading nor the chart.

### Tab row overflow — the shipped form is the specification *(D6, UX-DR22)*

Shipped as #702; recorded here so every tab row is held to it.

- `overflow-x: auto`, `overflow-y: hidden`; tabs keep their intrinsic width
  (`flex: none`) so overflow is real overflow rather than compressed labels;
- `scroll-snap-type: x proximity` with `scroll-snap-align: start` on each tab, so
  a tab never comes to rest half-cut — being half-cut is what made the fourth
  Wealth tab read as the last one;
- a **right-edge fade** as the affordance, one-sided on purpose: a symmetric fade
  dims the first tab at desktop width, where there is no overflow to signal;
- **the active tab is in view on arrival** *(issue 857, board 04 of the
  2026-09-23 pass)*: the `AreaTabs` hook scrolls the `aria-current` tab into the
  row's view on mount — the row, never the page; no animation under
  `prefers-reduced-motion` — and marks the edges the row rests on
  (`data-scroll-start`, `data-scroll-end`). **The fades follow the edges, not a
  fixed side:** away from the start a 24 px left fade says tabs lie before;
  at the end the right fade goes, because on Risk the last tab *is* the active
  one and a fixed right fade would cover it; a row resting on both edges (no
  overflow, desktop) carries no mask. Without script the row keeps the
  one-sided right fade above. **The detail pane's row is held to the same
  clause** *(Sprint 18 U5, issue 1033, board `ux-design-2026-10-02/07-phone-390`
  H7.2)*: its `DetailTabs` hook carries the same mount half for the
  `aria-selected` tab, `.detail-pane-tabs` joins the three edge rules, and the
  server renders the row with `data-scroll-start`, so its first paint, before
  the hook runs, carries only the right fade;
- **the row's end is a tab boundary** *(issue 876, pick G10 = A of board
  `ux-design-2026-09-24/10-area-tab-end`)*: when the row overflows, the
  `AreaTabs` hook gives it a trailing inset (`padding-inline-end` from
  `--area-tabs-tail`, 0 by default on `.area-tabs`) as wide as the distance
  from its maximum scroll to the next tab start, and brings the active tab to
  rest on the last tab start at or before its centring target at which it is
  whole (else the first after); a row that does not overflow gets no inset. The
  browser clamps a target past the maximum scroll, and the maximum scroll lay
  mid-tab, which is how Tax and Risk rested with a fragment of "Cashflow" under
  the left fade. The inset is re-measured on resize and restored after a patch,
  like the edge marks; its cost is a little empty space after the last tab at
  the row's end. Measured in Chromium at 390 px: every Wealth page rests with a
  whole tab at the left, on arrival and when swiped to the end. The detail
  pane's row takes the same inset from `--detail-tabs-tail` (Sprint 18, H7.2);
- **the row's container has a zero floor** *(2026-10-07, issue 1063, Sprint
  19 PR γ U4; board `mockups/ux-design-2026-10-04/06-phone-wealth`, rule
  ⑤)*: a row scrolls inside itself only if no ancestor grows to its
  min-content. The securities split workspace
  (`.securities-workspace--split`) is a grid whose one column was an
  implicit `auto`, so the detail pane's min-content — its nine `flex: none`
  tabs, about 760 px — set the column's floor, and with the pane open at
  768 px the page measured 785 px, a 17 px sideways scroll. The column is
  now `grid-template-columns: minmax(0, 1fr)`: the page is the window, and
  the tab row scrolls inside itself with its fade. A grid or flex ancestor
  of a tab row gives it the same zero floor. *Amended 2026-10-07 (issue
  1063 on the chart tab, the U3 review; board
  `mockups/ux-design-2026-10-04/06b-chart-toggles-768`, before / after):*
  the chart tab's toggle row (`.chart-toggles`) wraps at every width, not
  only in the 720 px phone block — its ten German toggles kept one line
  wider than the pane and the page scrolled 239 px sideways at 768 px, 203
  at 1024 and 27 at 1200. *Amended 2026-10-07 (issue 1063 in the detail
  head, the closing act's edge-case finding 6):* a stored name with no
  break opportunity was the detail head's min-content, so the page scrolled
  sideways and the pane's Edit, Split, fullscreen and close buttons went
  off the screen — a 74-letter synthetic name measured 629 px of sideways
  scroll at 390, 253 at 768 and 217 at 1024. The head's `h2` takes
  `overflow-wrap: anywhere`: the name breaks mid-word only when nothing
  else fits, and its min-content drops with it (`break-word` would not).
  The title block keeps its min-content floor — a `min-width: 0` there was
  measured and left out, because it let the ISIN line run past its column
  toward the buttons. After: no sideways scroll at 320, 390, 768, 1024 and
  1200, every button on the screen, and a name that breaks at spaces wraps
  exactly as before;
- **no scrollbar** — a phone renders none anyway, and the fade plus snap carry
  it; keyboard users reach off-screen tabs by tabbing, which scrolls them in;
- **the baseline is an inset box-shadow, not `border-bottom`.** This is the
  non-obvious constraint and it is recorded so a later refactor does not undo it:
  `overflow-x: auto` computes `overflow-y` to `auto`, and the active tab's
  `margin-bottom: -1px` — which exists so its 2px underline paints over the 1px
  baseline — then either raises a vertical scrollbar or, under
  `overflow-y: hidden`, is clipped at the padding box so the underline renders
  1px thin with grey beneath it. An inset shadow paints on the padding box below
  the children, so the overlap survives and nothing overflows vertically.
- **No tab row wraps, and none collapses into the burger** (UX-DR22).

**Which tab row is a tab widget, and its keyboard contract** *(issue 837,
Sprint 14 plan D-3, pick E4-A, 2026-09-23; board
`ux-design-2026-09-20/05-detail-tablist`).* The two tab rows are different
objects and are marked differently on purpose. `.area-tabs` is navigation —
`<a href>` inside a `<nav>` with `aria-current="page"` — and carries **no**
`tablist` role. `.detail-pane-tabs` switches panels inside one pane and
changes no route, so it **is** a tab widget and carries the full pattern:

- `role="tablist"` on the row, `role="tab"` on each `<button>`, and
  `aria-selected` as the strings `"true"`/`"false"`;
- a **roving tabindex** — `tabindex="0"` on the selected tab, `"-1"` on the
  rest — so the row is one tab stop, not nine;
- **Arrow Left/Right** move to the previous/next tab and wrap at the ends,
  **Home/End** jump to the first/last (the `DetailTabs` hook in
  `layout_view.ex`); activation is automatic — the focused tab is selected,
  so the stop and the selection never disagree after the server patch;
- **`aria-controls` only on the selected tab**, because a panel is in the DOM
  only while its tab is active and an `aria-controls` naming an absent id is
  invalid markup;
- the 2px accent focus ring, inset (`outline-offset: -6px`) because the row
  clips vertically, which also keeps a 2px gap above the active tab's own
  accent underline.

A new row that switches panels without changing the route takes this
contract; a row of links takes `aria-current` and no role. Dropping the role
(variant B) was rejected: it would announce nine unrelated buttons and make
the app's two tab rows disagree about what a tab row is.

**The rule: a new tab row is added to the sweep in the same commit that adds
it.** The five declarations above are what a reader has to be told; what a
diff has to be held to is that no tab row exists outside
`css_layout_sweep_test.exs`, which today enumerates `.area-tabs` and
`.detail-pane-tabs` by name and will enumerate the next one only if someone
puts it there. `.detail-pane-tabs` is why the rule is written this way: it
carried `overflow-x: auto` and the forbidden `border-bottom` and none of the
rest until issue 817, and it is the row *most* likely to overflow — the
primary navigation of a reading surface in a pane whose default width is
roughly 360 px. The sweep now asserts the five declarations and the absence
of the `border-bottom` on it as well as the fade on `.area-tabs`, so a later
refactor cannot quietly undo the non-obvious clause.

### Transactions — the target vocabulary *(Part 4)*

`transaction_management_live.ex` predates this language. It adopts, with no new
components invented for it:

- the **workspace layout** (`workspace-section` blocks, top-bar title, no nested
  panel chrome) that every other area already uses;
- the booking form as **one `{components.panel}`**, its fields as
  `{components.native-control}` — since issue 803 that panel is the
  **booking drawer** (Components → Booking drawer): opened from the history's
  head, a bottom sheet under 720 px;
- the history as a **data table** with the D2 chip row above it — the same chips,
  so the filter vocabulary is learned once and applies in two places;
- **no view switcher** (see EXPERIENCE.md for why); the depot select is the
  control that determines where a booking lands, and it is labelled as such.

**The history's heads, columns and figures** *(2026-10-07, issues 1083, 1084,
1073 and 1090's history item, Sprint 19 PR γ U1; board
`mockups/ux-design-2026-10-04/03-history`, picks J3 A and J3.2 A; plan D-4)*:

- **The subtitle names the scope** (EXPERIENCE.md: a surface states its scope
  in its subtitle or basis line): "Alle Buchungen über alle Konten und
  Depots" (English "Every booking across accounts and depots"). "Manuelles
  Kauf- und Verkaufsjournal" stood over a history of every kind. Under 560 px
  the subtitle is hidden, as every page's is.
- **A month head carries the count alone**: the month, then "6
  Transaktionen" (`.tx-group-month`, `.tx-group-subtotal`), in the table's
  `tr.tx-group-head` and the phone list's `li.phone-rows__group` alike. It
  used to add every row's gross amount per currency, unsigned and whatever
  its kind — buys the rows show as "-", deposits, sales and a "Saldo
  gesetzt" level — into a figure that was neither a cash flow nor a turnover.
  The sums per kind and currency are the filter summary's, directly above,
  under its basis line; a signed net head (J3 B) waits for correct row signs
  and sign colour on every row (`:518`, `:706`), and turnover by kind (J3 C)
  would repeat the summary without its basis. H2's "the month subtotal
  follows" a deleted row stays true: the count follows.
- **The default columns are Datum · Typ · Wertpapier · Konto · Stückzahl ·
  Preis · Betrag.** "Konto" (msgid "Account", the chip family's word) is the
  `account` key, in the picker's "Buchung" group; like every picker column it
  is the human half of API fields (issue 732): `cash_account_id`, a
  transfer's `counter_cash_account_id`, else `securities_account_id` and a
  security transfer's `counter_securities_account_id`. The cell names the
  cash account the Betrag moved through — the Betrag is that account's
  view; a cash transfer reads "Demo Cash → Tagesgeld", sender first; a
  security transfer names both of its depots the same way, "Depot 1 →
  Depot 2", as the delete dialog's box does; a booking with no cash account
  (a delivery) names its depot; a split names none and the cell stays
  empty, as Wertpapier does for a booking with no security. A receiving
  account or depot the page's lists do not carry is left out, never named
  by id. Plain text like Wertpapier, each stored name in its own `<bdi>`
  (H8.8), the " → " outside them. A reader with a stored column choice
  (ColumnPrefs) keeps it — a choice without `account` renders without
  Konto — and finds "Konto" unticked in the picker. The phone row stays the
  table condensed (UX-DR27), its subject the security, else the Konto
  cell's names: the cash account, a cash transfer's both ("Demo Cash →
  Tagesgeld", each in its own `<bdi>`, the line one inline span), else the
  depot — so a transfer that reads as arriving in the receiver's view still
  names where the money came from (the story's review). One deliberate
  difference: the delete dialog's box names a buy's depot (R10f, the
  account its sentence names); the column names the account the money
  moved through.
- **The table fits its wrapper** (the story's review): a reading table, not
  a matrix — the Risk tables' fit pattern (`.risk-fit-table`) at every
  width. `.data-table-wrapper > #transaction-list { min-width: 0; width:
  100% }` opts out of the scroller's `min-width: max-content`; the
  Wertpapier and Konto cells (`.cell-name`) wrap between words, at least
  12ch wide, `overflow-wrap: break-word` with `hyphens: auto` — the
  contribution table's name rule (R4), never `anywhere`; the date
  (`.cell-date`) and the kind (`.cell-kind`) stay on one line; the figures
  keep `.num`'s `nowrap` and alignment. Before it, the default Konto column
  took the table past its wrapper at 1200 px (1092 px of table in a 922 px
  scroller on the demo seed; 1223 px with a 60-character name and a
  transfer), Preis and Betrag out of view with no cue; after it, 922/922
  with every column in view. UX-DR15's scroller stays the fallback where
  the eight columns' floor is wider than the wrapper (about 780 px: 1024 px
  with the sidebar open, 768 px).
- **A transfer's sign is the account in view's.** With the account chips
  selecting a transfer's receiving account and not its sender, the row reads
  the money arriving ("+200,00", as the running balance beside it rises by
  200), on the phone row and in the delete dialog's box too; otherwise it
  reads from the sender ("-200,00"), the account the Konto cell names first.
- **The Betrag is a flow, signed and uncoloured** *(Sprint 21 γ3, issue
  1147; board `mockups/ux-design-2026-10-09/03-history-drawer`, pick N10
  A)*. Every inflow carries an explicit "+" ("+12,40" a tax refund,
  "+1.500,00" a deposit) and every outflow its "-" ("-4,90" a fee), in the
  cell, the phone row and the delete dialog's box, through
  `Format.signed_decimal/2`; `signed_money/3` keeps deciding the direction
  (the kind, a transfer's side). No sign class colours the cell or the phone
  row: a flow's sign is a direction, not a gain (the contribution table's
  rule), so a buy does not read as a loss nor a deposit as a gain. The sign
  is the text carrier the Accessibility Floor asks for and reads the same in
  forced colours. A zero is unsigned ("0,00"); a set balance is a level and
  keeps its stored sign, unsigned when positive ("3.250,00"); a booking that
  moves no cash (a delivery, a security transfer) has no direction in a cash
  account and keeps its bare figure.
- **The Betrag is the cash the row moved in its account** *(Sprint 21 α11,
  issue 1209; board `mockups/ux-design-2026-10-09/03-history-drawer`)*. The
  cell, the phone row, the delete dialog's box and the filter summary read
  one figure: the cash leg `Projection.effects/1` gives the booking on its
  own cash account (`Projection.cash_amount/1`), the leg the running balance
  folds. A buy's fees and taxes are in it and a sell's are out of it,
  whichever route stored the row: the API and the drawer's own
  same-currency buy store no gross amount, and a buy of 20 × 48,20 with a
  fee of 1,00 reads -965,00, as the Saldo falls 965,00 (it read -964,00).
  The summary sums the same figure, so Σ Betrag over one account equals the
  Saldo's change; its basis line reads "Anzahl und bewegtes Geld je Art der
  Transaktionen, die dieser Filter auswählt — je Währung in der Richtung
  ihrer Art summiert und nicht umgerechnet; ein Verkauf, dessen Gebühren
  und Steuern seinen Erlös übersteigen, mindert die Summe der Verkäufe."
  (English "Counts and the cash moved per kind of the transactions this
  filter selects, summed per currency in each kind's own direction and not
  converted; a sell whose fees and taxes exceed its proceeds lowers the
  sells' sum."; it read "summed per currency, unsigned and not converted"
  until the leg's sign reached the sum). A zero is unsigned: a buy at 0,00 reads
  "0,00", never "-0,00". A booking that moves no cash (a delivery, a
  security transfer) keeps its stored amount, else quantity × price, in the
  booking's currency; a split has none. The currency suffix of a row that
  moves cash is its cash account's (ADR-0015, amendment of 2026-10-07,
  point 1). The sign is the leg's, not the kind's: a sell of 1 × 0,00 with
  a fee of 1,00 (a worthless write-off) reads -1,00 as the Saldo falls
  1,00, and takes 1,00 off the Verkauf sum. The test pins Σ Betrag =
  Δ Saldo for a drawer buy, an API buy without a gross amount, a buy at 0,
  a sell and that write-off.
- **The security's Transaktionen tab names a cross-currency row's
  currencies** *(Sprint 21 α11, issue 1213; board 09, pick N9 A)*. A row
  booked in another currency than its cash account's (the drawer's
  settlement case) gets the `<small>` suffix the Preis cell already
  carries on every money cell: Gebühren and Steuern name the account's
  currency ("5,00 EUR"), Brutto the booking's ("1.000,00 USD", quantity ×
  price; a stored gross amount without a price is cash, in the account's).
  A same-currency row stays bare — the Depot USD buy, and the buy imported
  in Portfolio Performance's form in its account's currency — because its
  Preis already names the one currency all its figures are in. The cells
  carry `data-role` `fees`, `taxes` and `gross`.
- **The price keeps its stored digits**: the Price column and the phone
  row's size ("12 × 41,1234") print a price as the notes drawer prints a
  stored figure (R10c) — every stored digit, trailing zeros trimmed, at
  least two places: 41,1234 and 93,1046 as stored, 24 as 24,00. They used to
  round to two places; the delete dialog's box reads the same size.
  *Amended 2026-10-07 (the PR γ closing act, edge-case hunter #2):* every
  stored digit **up to four decimal places**. The PP JSON importer derives a
  price as amount ÷ shares at the column's scale 6, so 1.234,56 EUR for 17
  shares was stored as 72,621176 and printed six digits of rounding residue
  beside the "72,62" of the security's Transaktionen tab. It now reads
  72,6212 in the history, the phone row ("17 × 72,6212") and the delete
  dialog's box, and the Transaktionen tab's Preis column follows the same
  rule, so one booking reads the same on both surfaces. 41,1234, 93,1046 and
  24,00 are unchanged. *Amended again 2026-10-07 (the closing act's cascade,
  layer 2):* the four-place cap printed a price under 0,00005 as zero — a
  stored 0,000045 read "0,0000", in the history, the phone row
  ("1.000.000 × 0,0000") and on the Transaktionen tab — and cut any price
  under 1 to fewer digits than it carries (0,001234 read "0,0012"). **A
  price under 1 keeps at least three significant digits:** its stored
  digits up to two places past its first non-zero one, and never fewer than
  four places, so 0,000045 reads 0,000045 and 0,001234 reads 0,00123. A
  price of 1 or more keeps the four-place cap. No non-zero price prints as
  zero. *Amended 2026-10-31 (Sprint 21 γ3, issue 1148; board
  `mockups/ux-design-2026-10-09/03-history-drawer`, pick N11 A):* **the
  price names its own currency**, the booking's (`currency_code`), as the
  value suffix (`<small class="value-suffix">`) in the Price cell, and after
  the price in the phone row's size and the delete dialog's box ("8 ×
  100,00 USD"). It is the security's currency for a cross-currency trade
  and the account's for a trade an import booked in the account's currency
  (ADR-0015's amendment), so "100,00 USD" beside "-806,00 EUR" and "88,10
  EUR" for the same USD security are each right without the reader
  comparing figures. A split's ratio and a dash (a dividend, a split's
  Price cell) carry no suffix — on the security's Transaktionen tab too,
  whose Preis already named the booking's currency and printed "— USD" on
  a row with no price.
- **`.phone-row__ids` breaks anywhere** (`overflow-wrap: anywhere`): a stored
  name with no break opportunity wraps inside its phone row instead of
  running over the figures and off a 390 px screen. Its text is the flex
  container's anonymous item, whose min-content width then shrinks to a
  glyph — the delete dialog's R8 fix, on the class. The rule is on the
  class, so it holds for **every phone list** that carries the line, not
  only Transactions: the securities list, a security's Trades and Quotes
  tabs, Realized trades on Income, the contribution rows, the merge records
  on Accounts & depots, and the delete dialog's box (which keeps its own
  rule on its one inner span as well).

## Amendment 2026-08-22 — the computing cue marks the seconds class (#723)

The #711 activation measurement (recorded in ADR-0039's 2026-08-18 amendment)
split the "computing cues across the app" report into two causes: the daily
performance walks cost **seconds** (~9.5 s at 200 securities / 4,000
bookings), while everything else a surface waits on is **20–400 ms** — those
figures showed a cue not because they are slow but because `start_async`
renders a placeholder while they load. The cue was the loading pattern, not
the cost.

**Decided (designer): the spinner-and-"computing" cue is reserved for work in
the seconds class — today, only the walks.** A sub-second figure still loads
asynchronously (the first frame must never block on a read), but its
placeholder is the **silent block or value skeleton** (UX-DR20) with
`aria-busy` and no cue: at that latency the cue cannot be read before it is
replaced, so it only registers as flicker.

Concretely, per surface:

- **Wealth header** — the valuation slots (total, cash quote) wait silently
  (`data-waits="valuation"`); the TTWROR/period slots keep the cue
  (`data-waits="performance"`).
- **Wealth performance chart** — keeps the cue (it waits on the walk).
- **Wealth allocation table and cash section** — silent skeletons.
- **Dashboard "Off target" card** — silent skeleton. (Its report is
  allocation-class; that its arrival can today be delayed by sharing one
  async task with the walk-backed value card is a loading-architecture
  observation, not a cue question — noted, not reshaped here.)
- **ADR-0032 §6 stale-serve labels** ("recomputing" beside a served stale
  figure) are untouched: they label a VISIBLE value's freshness, which is a
  different statement than a placeholder.

Pinned by `portfolio_live_test.exs` ("the computing cue marks the seconds
class only") over the deterministic dead render.

## Amendment 2026-08-22 — the facet family and its two notices (issues 724, 725, 726)

The Cash-flow area went from one facet to four in one batch. Two of the
shapes that came out of it are area-agnostic and belong here rather than in
one LiveView; the third is a note about which component the facets use.

### Facet navigation uses the segmented control, not a second tab level

A facet is a **`?tab=` URL** (`/cashflow?tab=realized`), rendered as `patch`
links inside a `segmented-control` marked `data-role="cashflow-facets"`, with
`aria-current` on the active one. Links, not client state: a facet a reader
can send to someone, bookmark and reload is worth more than one that
animates.

The segmented control rather than a second tab row, because the four facets
are **four framings of one area's data**, which is what UX-DR16 class 2
already describes — the same relationship the period control has to a chart.
A second tab *level* would claim these are sub-destinations of the Cash-flow
page; they are alternative readings of it. `/portfolio?tab=allocation` uses
first-level area tabs for a genuinely different information architecture and
is not the precedent here.

**A row of one facet does not render.** A single option answers no question
and reads as a promise of siblings that may never arrive.

### UX-DR25 (new) — an excluded row is named where the total is read

When an aggregate cannot include a row, the surface states **how many** and
**which** — beside the figure, not in a tooltip and not only in the payload.
This generalises the excluded-and-named shape of ADR-0041 into an appearance
rule, because Sprint 8 built it three times: a sale with no rate for its
close date, a flow with none for its booking date, a cost with none for its.
The component is the `attention` data note (UX-DR17), so the severity says
"your figure is incomplete", not "something is broken".

Three clauses:

1. **The count and the identifying names both render.** A count alone tells a
   reader something is missing without saying what; names alone hide the size
   of the gap.
2. **The excluded row keeps its native figure and never shows a converted
   one.** Printing the native number in a base-currency column is the
   currency-mixing the exclusion exists to prevent.
3. **No call to action that cannot act.** The realized-gains note carries no
   link. Rate sync fetches the ECB *daily* feed, so it cannot fill a past
   booking date, and there is no path today for entering a historical rate by
   hand (issue #737) — so the note says that instead. A control that would
   not help converts a stated limit into a failed attempt, which is worse
   than no control. The note said "Store the missing exchange rates." and
   pointed at a page with no rate control at all until this batch removed it.

**Income joins the three** *(security review 2026-10-12, K07; board
`mockups/ux-design-2026-10-27/05-income-rate-path`, pick Q5 A)*. The income
facet counted a payment with no rate path to the base currency at parity,
one to one; it now excludes it from every figure — the bars, the year
labels, the matrix, the top contributors and the per-position table — and
names it in `#income-excluded`, an `attention` data note in its own
`.workspace-section` between the facet's basis line and "Annual overview",
with `fx_backfill_control/1` inside it as on Realized: "1 payment could not
be converted — no stored exchange rate to EUR on or before its booking date
— and is excluded from every total. Affected currency: CHF (Velden Water
AG)." / "1 Zahlung konnte nicht umgerechnet werden — kein gespeicherter
Wechselkurs nach EUR an oder vor ihrem Buchungstag — und ist aus jeder Summe
ausgeschlossen. Betroffene Währung: CHF (Velden Water AG)." Each currency
carries its securities in parentheses (an interest payment naming no security
adds none; a coupon names its bond, issue 928). *Amended 2026-10-31 (issue
928, board `mockups/ux-design-2026-10-09/09-money-states` ④):* a coupon that
names its bond is that bond's row in "Je Position" and "Top-Beiträge", and
the year detail names the bond where it read "Zinsen"; the interest naming
no security keeps the row "Zinsen". The bars, the matrix and the totals
split by kind and do not change. The
drilled year's payments table keeps the payment in its own currency, which
clause 2 allows: that table lists native amounts. The facet's ⓘ states the
rate rule the code applies — the most recent stored rate on or before each
booking date, a payment with no such rate excluded and named — and after a
backfill that stores its day's rate the payment converts and the note goes.

### UX-DR26 (new) — a deliberate limit is stated on the surface that lacks it

Where a surface stops short **by decision**, it says so where a reader would
otherwise look for the missing part. The Costs facet's composition line ends
with the sentence that it stays at overview level on purpose, with no
per-security or per-transaction breakdown (issue #726's requirement, where
the "only" *is* the requirement). Without it the facet reads as unfinished,
and the next reader — human or agent — offers to finish it.

The same clause covers a **stated difference** between two figures a reader
could otherwise reconcile by subtracting.

**The Costs matrix's "Gesamt" row prints each month** *(amended 2026-10-31,
Sprint 21 γ4, issue 1210; board `mockups/ux-design-2026-10-09/04-wealth-income`
④, before/after; ADR-0015's amendment of 2026-10-07, identity 2)*. It
spanned its twelve month cells with one empty cell, so a January with 5,00
of fees and 1,00 of taxes never showed its 6,00. The row now has a `.num`
cell per month, the read's `months[m].total` (fees + taxes, with
`computation_basis.totals` stating it) printed as the series rows print
theirs, the Matrix-zero dash where a month sums to zero, then the year's
total: 14 cells, 32 px tall; at 390 px the matrix scrolls in its own
scroller as before (UX-DR15).

**Built state.** Both rules ship across the three new facets. The rules are
written to be surface-agnostic; nothing outside the Cash-flow area has been
audited against them yet, which is a named remainder rather than a claim of
completeness.

## Amendment 2026-08-22 — the subject column stays reachable (#730)

The Sprint 7 walkthrough at 390 px found both wide tables putting the figure
the operator just asked for at the far right of their own scroller: narrowing
to one account summons the history's **Saldo** column as the seventh of
seven; picking a drift chip narrows rows by **Drift**, the last column.
Containment was correct (each table owns its scroller, UX-DR15); priority
was not.

**Decided (designer): a surface's SUBJECT column — the one the surface's
interaction is about — pins to the right edge of its own scroller**
(`.col-subject`: `position: sticky; right: 0`, opaque background, a border
for the seam). The middle columns scroll beneath it, so the summoned figure
is on screen at the moment it is asked for, at every width — sticky is inert
while the table fits, which is why the rule needs no media query. *(Built
as stated only since Sprint 18, issue 1009: the table, not
`.data-table-wrapper`, was the sticky container, and the seam is now an
inset shadow — see Amendment 2026-10-03.)*

The issue's draft wording ("the subject column *sorts before* its context
columns under narrow width") was deliberately not taken: CSS cannot reorder
table columns, so a sort-order fix would mean markup that reshuffles when a
chip toggles — a jumping table — or a second, narrow-width column set that
hides data. Pinning keeps one column order and hides nothing.

Applied to: the transaction history's Balance column (when summoned) and the
allocation drift table's Drift column (header, category, position, cash and
unassigned cells). The flat positions table's subject is its Drift **with the
hint beneath it in the same cell** — one pinned column, the anatomy of the
tree's position rows (issue 911, pick H4 variant A, Amendment 2026-10-03);
there is no separate Hint column.

## Amendment 2026-09-12 — appearance decisions from the whole-surface UX review

Rules are in `EXPERIENCE.md` → Amendment 2026-09-12; the evidence and the
variants in `../ux-review-2026-09-12.md`. Appearance decided here:

- **Top bar title:** `.topbar-page h1` takes `line-height: 1.3` and loses
  `overflow: hidden`; the ellipsis clip moves to the `.topbar-page` container
  as `overflow-x: clip`. The line box must clear a capital umlaut at 1× DPR —
  "Übersicht" rendered as "Ubersicht" on every Overview shot since the top bar
  was built, including the committed docs screenshots.
  *Amended 2026-10-07 (issue 1086, Sprint 19 PR γ U4; board
  `mockups/ux-design-2026-10-04/06-phone-wealth`, rule ③):* the heading is
  a grid item and takes `min-width: 0`. At `min-width: auto` it stayed as
  wide as its text (144 px of "Konten & Depots" in a 124 px box at 390 px),
  so it never overflowed itself, its own `text-overflow: ellipsis` never
  drew, and the container's clip cut the title mid-glyph ("Konten & Depc").
  With the zero floor the heading shrinks to its box and ends in the
  ellipsis, "Konten & De…". The container's `overflow-x: clip` and the
  heading's ellipsis and `nowrap` stay as they are.
  *Amended 2026-11-06 (Sprint 26 closing act, the design critic on P1):*
  under 420 px, where the privacy switch shares the row, the heading is
  14 px at `line-height: 1.2` and `white-space: normal`, so a title too
  long for one line wraps onto a second instead of ending in the ellipsis.
  Whether it fits on one line depends on the device's font (no web font
  ships): a fit by pixels held on one machine and not on CI's runner. The
  browser test measures the title in the page's font and again in a wide
  monospace font.
- **Value suffix:** inside {components.value-slot} the currency renders as a
  `<small>` at {typography.stat-label} size and {colors.text-muted}, 4 px
  after the digits. The digits keep tabular numerals and never wrap.
- **Matrix zero:** "–" (en dash) centred, {colors.text-muted}, in the cell
  where a sum is 0,00. *Amended 2026-11-01 (the γ closing act, DB2):*
  {colors.text-subtle} measured 2.64:1 on the panel (3.03:1 dark), below
  the text floor and barred for content by the computed contrast table;
  {colors.text-muted} measures 5.89:1 (5.91:1 dark), the table's rows. *Amended 2026-10-31 (issue 1149, board
  `mockups/ux-design-2026-10-09/04-wealth-income`, found while drawing 4 and
  5):* "0,00" means displayed as 0,00 — a month of 0,004 or −0,004 is the
  dash too — and the rule holds in every matrix of the Cash-flow page: the
  Income, Trades, Flows and Costs matrices' month cells. The total column
  stays a figure.
- **Stale marker in a value cell:** the `:alert_triangle` glyph at 12 px in
  {colors.warning}, the word "veraltet" and the quote date in
  {typography.table-cell}, on the line under the price. A clock glyph
  (`:clock`, 24×24 house idiom: a circle with hour and minute strokes) is
  added to the icon set for the State Patterns freshness note; the list row
  uses the triangle because it is the attention severity's glyph and the row
  has no room for a second one.
- **Two-line phone rows (UX-DR27):** `grid-template-columns: auto 1fr auto`,
  10 px column gap, 10 px block padding, 1 px {colors.border} between rows;
  name at {typography.table-cell} weight 600, the identifier line at 12 px
  {colors.text-muted}, the figures right-aligned with tabular numerals and
  the second figure (change, quantity) as a 12 px line under the first.
- **Sunburst centre:** three lines — the category in {typography.stat-label},
  the value at 20 px weight 700, the actual/target pair at 11 px muted; the
  centre never paints a colour of its own. *Amended 2026-11-05 (Sprint 24
  P1, #1366 line 1, the owner's report of 2026-11-04; no picture, so no
  board):* a tapped slice holds the centre until the reader lets it go: a
  tap on the centre (its text lets the tap through to the chart), a tap
  outside the chart, a second tap on the selected slice or Escape brings
  „Allokiert“ and the total back; a tap on another slice moves the
  selection. Only while a slice is selected does the figure listen
  (`phx-click`, `phx-click-away` and an Escape-only `phx-window-keydown`,
  all `clear_segment`), so otherwise a tap elsewhere on the page sends
  nothing. Pinned in Chromium by
  `test/browser/sunburst_centre_return_test.exs`.
- **Facet control and view switcher:** placed inside `.workspace-section`, so
  they take its padding; no negative margins.
- **Picked variants (owner, 2026-09-14):** C1 **A** (two tiers), C2 **B**
  (a four-cell KPI strip under the value card; the rule is UX-DR2 as amended
  2026-09-14), C3 **A** (two-line rows), C4 **B** (chips behind "Filter (n)"
  as a bottom sheet), C5 **A** (popover on the trigger), C6 **C** (a side
  drawer, a bottom sheet on the phone), C7 **A** (reading overview), C8 **A**
  (column head), C9 **A** (chips with a scope line). The anatomy of each is
  written into Components by the story that builds it (D-2 of the Sprint 12
  plan); until then the mockup named in the review's Part 3 illustrates the
  pick, and the spines specify.
- The mockups under `mockups/ux-review-2026-09-12/` are rendered from
  `priv/static/app.css` itself (linked relatively) with a thin `mock.css`
  frame, so every proposal already uses the shipped tokens and components.
  They illustrate; the spines specify (the clause in `EXPERIENCE.md` → Visual
  references holds).

### KPI band — two tiers *(C1-A, issue 797)*

`{components.stat-card}` in two variants on the Wealth Holdings tab; one
band per area, so the Allocation & targets tab carries the summary line
below instead of the band (EXPERIENCE.md → Amendment 2026-09-12 → Stat card,
extended).

- **Lead card** (`.stat--lead`): the stat anatomy at full size — label, 30 px
  value, a sub-line (`.stat__sub`) at {typography.stat-label} size in
  {colors.text-muted} with its figures at weight 650 in {colors.text}. Three
  in one row (`.kpi-band__lead`, three equal columns; one column under
  720 px): the total incl. cash with its securities/cash composition, the
  TTWROR with the period's absolute result, the IRR/MWR with its basis
  ("annualized · as of …", "not annualized · as of …").
- **Compact card** (`.stat--compact`): the same anatomy at half height —
  96 px minimum, 22 px value, 14/16 px padding. Four in one row
  (`.kpi-band__support`, four equal columns; two under 720 px): securities,
  cash quote with the cash amount, opening value with the net flows, wealth
  multiple.
- **Value suffix** in both: the currency as `<small class="value-suffix">`
  after the digits (the Value suffix rule above). The digits keep
  `white-space: nowrap`; the suffix may drop to its own line on a narrow
  card, the digits never break. **Amended 2026-10-07 (issue 1086, Sprint
  19 PR γ U4; board `mockups/ux-design-2026-10-04/06-phone-wealth`, rule ④;
  the design pass's spec conflict, resolved for EXPERIENCE.md → Value slot
  on the phone only):** under 560 px a compact card of Wealth's band
  (`#portfolio-kpis`) steps its value down from 22 px to 16 px,
  {typography.subsection-title}, the ramp's next step that fits, so the
  value and its suffix share one line there: at 22 px a six-figure amount
  ("182.450,30 EUR") dropped "EUR" under its digits on a half-width card,
  and 18 px still drops it. That one line under 560 px is all the amendment
  builds. Above 560 px nothing changed — the value stays 22 px — and a
  wider compact card may still wrap its suffix under the digits: measured,
  a five-figure amount drops "EUR" in bands between 721 and 880 px and
  again around 1024 px, where four cards share the row. A seven-figure
  amount on a phone may drop it as well. The digits never break. The step is scoped to Wealth's band: Risk's metric cards are
  compact cards too, and there a computed value would read at the 16 px of
  the "not computable" sentence (`.stat-empty`).
- **The opening-value label** *(2026-10-07, issue 1086, the same board's
  "after")*: "Anfangswert · Nettoflüsse (1J)" binds its "·" to the word
  before it with a no-break space, written in the template between the two
  msgids rather than in either msgid. On a half-width card the label breaks
  after the separator, so "·" ends the first line instead of opening the
  second; the space after it stays breakable.
- **Label row** (`.stat__head`): the label and its ⓘ side by side, the
  tooltip in its inline variant (`.metric-tooltip--inline`), so it reads
  with the label instead of pinning to the corner where the sub-line now
  sits.
- **States:** the value-slot rules are unchanged — the skeleton at the
  value's footprint with `aria-busy` while pending, the cue on the
  seconds-class figures, the count-up bar while settling — and the tiers
  reserve their height (132 px / 96 px) so nothing reflows when a value
  lands. Signed values take semantic colour; the sub-line's signed figure
  too.
- **Summary line** (`.kpi-summary`, the Allocation & targets tab): one 13 px
  line in {colors.text-muted} — "Total incl. cash", "Cash quote", "TTWROR
  1Y", each figure at weight 700 in {colors.text} (signed ones in their sign
  colour) — with the "All key figures → Holdings" link in the accent at the
  right end, keeping the picked view. `aria-busy` while either figure
  computes; a failed walk shows "—".

### The Overview's value card: what the total leaves out *(2026-10-06, issue 1081, Sprint 19 PR α M6; board `mockups/ux-design-2026-10-04/01-overview-total`, pick J1 A; plan D-3)*

The "Alles" card prints `total_with_cash`, which counts only what the
valuation can value. UX-DR25 is the rule for exactly this aggregate, so the
card's section names what the total leaves out, beside the figure. #703's
routing (the Overview keeps the count as the alarm, Wealth names) was written
for a condition *in* the total; this one is rows *out* of it.

- **The note:** one `attention` {components.data-note}
  (`data-role="wealth-card-excluded"`) under the card, inside the card's
  `<section>` (the placement rule). Its body reads, on board 01's data:
  "Nicht in der Summe: 2 Verrechnungskonten ohne Wechselkurs zu EUR — USD
  Settlement (1.850,00 USD), US Broker (60,00 USD) · 1 gehaltene Position
  ohne Preis — Placeholder Anleihe 2031 3,25%. Details in Vermögen →". The
  English source says the same ("Not in the total: … Details in Wealth →").
- **The groups, in this order**, separated by " · ", each with its count
  (`ngettext`) and its names after an em dash:
  1. the cash accounts with no rate path to the valuation's base currency
     and a non-zero balance, each with its native balance as the Wealth
     unvalued-cash note prints it, "USD Settlement (1.850,00 USD)" (UX-DR25
     clause 2; an empty account leaves nothing out and is not named);
  2. the held positions with no price (`unvalued_reason: :no_price`), by
     name;
  3. the held positions with a price but no rate path (`:missing_fx`),
     "… ohne Wechselkurs zu EUR — Harborline Freight (Kurs 12,40 USD)"
     ("(price 12.40 USD)" in English), the native price as Wealth's
     missing-FX note prints it, **labelled as the price** (closing act of
     PR α, UAT): under "Nicht in der Summe" a bare bracket reads as the
     amount left out, which a cash account's bracket in group 1 is and a
     position's price per unit is not.

  A group with no member is absent; **with no group there is no note**
  (UX-DR2: no all-clear). A security held in several depots counts once;
  two securities that share a name count twice.
- **"+N":** each group lists at most six names, then "+N" — Wealth's rule,
  the count taken before shortening so it stays true.
- **One set of helpers for both screens:** the note reads only the
  valuation the card already reads (`cash_balances[].valued`,
  `positions[].unvalued_reason`; no new query), and its names and its
  shortening come from the helpers Wealth's notes use, moved into
  `PortfolixirWeb.ValuationNotes`. Wealth's notes render as they did; the
  "Kurs" label of group 3 is the Overview's own, since Wealth's missing-FX
  sentence already says the position "hat einen Preis" and keeps "Harborline
  Freight (12,40 USD)". **One further difference is deliberate:** a retired security still held with no
  price is named here, because the total under which the note sits leaves
  it out; Wealth's no-price note leaves it out (PR #1102), because that note
  links to `?dq=missing_quote`, a list without retired securities, and its
  count must equal that list.
- **The link, and no control** (UX-DR25 clause 3): "Details in Vermögen →"
  links to `/portfolio?period=ytd`, as the card does — the session's view,
  with no `?view=` and no stored choice. The rate sync and a price are fixed
  on Wealth, so the note carries no button that cannot act from here.
  *Amended 2026-10-31 (issue 1122, Sprint 21 γ1; board
  `mockups/ux-design-2026-10-09/01-overview` ④, option 3, adopted by Sprint
  20's D-4):* **the card's period travels.** The note's link and the card's
  own `href` carry `?period=ytd`; Wealth reads `period` in `mount/3` (a
  period token, else 1J) and stores nothing, so the next plain visit opens
  at 1J. **Where the session's view is not the card's,** one sentence before
  the link names both: "Vermögen ist gerade auf die Ansicht „Nur Neuzugang“
  eingegrenzt; diese Summe zählt „Alles“." (English "Wealth is currently
  scoped to the view “Nur Neuzugang”; this total counts “Everything”.";
  `data-role="wealth-card-view"`), each name stored text in its own `<bdi>`
  (H8.8), the card's being its own label (`name || "Alles"`). With the views
  equal the note is as before. No choice is made for the operator (#1081's
  rule; EXPERIENCE.md Flow 3): `?view=` would store one (`ViewScope`). The
  sentence lives in the note, so with nothing left out of the total there is
  no sentence either (board 01, found while drawing 3, filed apart).
- **The section is not a `.grid`.** It holds one card in every state (the
  card, the stale-value article, the skeleton). As a second `.grid` item the
  note became a second column and the card shrank to 457 px at 980 px; with
  `grid-column: 1 / -1` auto-fit stopped collapsing the empty tracks and the
  card shrank to 221 px (both measured on the board). `.workspace-section`
  is already a one-column grid with the 16 px gap, so without `grid` the
  card keeps its full width at 980 and 390 px and the note takes its own
  row under it.
- **One status region:** the section carries one `role="status"` wrapper
  (`#dashboard-wealth-card-status`) that exists before the async read lands,
  as the data-quality line's does, so the note arriving with the card is
  announced once (UX-DR17). Empty, it takes no room in the section's gap
  and stays in the accessibility tree: `.wealth-card-status:empty {
  position: absolute }`, shared with the merge dialogs' and the booking
  delete's regions, the page result slot's idiom (#1119). `display: none`,
  which this sentence prescribed until Sprint 20, takes an empty region out
  of the tree, so its note would enter the tree with it, unannounced; out
  of the flow and empty, the region paints nothing and takes no row, so the
  picture is the same.
- **The Overview now carries two UX-DR25 notes**, each beside its own
  figure: this one under the total, and the trades card's under its head.

### Overview KPI strip *(C2-B, issue 798; the rule is UX-DR2 as amended 2026-09-14)*

`{components.kpi-strip}`: four fixed cells of the stat anatomy in one framed
row under the value card — TTWROR 1Y with the IRR/MWR sub-line, the cash
quote with the cash amount, the last booking with its kind label and
subject, the quotes with the newest stored quote date and the "n stale"
sub-line only when n > 0.

- **Frame** (`.kpi-strip__cells`): one {colors.border} frame with
  {rounded.lg} and {shadows.panel}, the cells divided by 1 px
  {colors.border}; two by two under 680 px (the third cell loses its left
  border, the second row gains a top border). *Amended 2026-10-31 (issue
  1114, Sprint 21 γ1; board `mockups/ux-design-2026-10-09/01-overview`, pick
  N2 A):* the switch moved from 560 to 680 px, the 560 px block's three
  rules moved, not added to. The widest value, a date ("02.10.2026"), is the
  floor, and it depends on the reader's font: the app names Inter but ships
  no font file, and with DejaVu Sans, the common Linux fallback, four
  columns cross the cell's edge up to 597 px and sit in the padding up to
  664 px. 680 px clears it with 15 px to spare for a wider fallback. The
  value keeps its 20 px at every width; between 561 and 680 px the strip is
  59 px taller (186 px at 600 px).
- **Cell** (`.kpi-strip__cell`): a link, 84 px minimum, 14/16 px padding;
  {typography.stat-label} label, 20 px weight-700 value in {colors.text}
  (signed values in their sign colour, a not-computable value as a muted
  "—"), 12 px muted sub-line. Hover paints {colors.hover}; focus is the 2 px
  accent ring inside the cell.
- **Stale sub-line** (`.kpi-strip__sub--attention`): {colors.warning},
  weight 600, the `:alert_triangle` glyph at 12 px before the count — the
  attention severity's glyph, as on the list row's stale marker.
  *Amended 2026-10-06 (issue 1081, pick J1.2 A):* the count keeps its
  catalog scope — the `stale_quote` predicate its link opens, benchmarks and
  retired securities left out of both — and says so: "25 veraltet im
  Katalog" (English "25 stale in the catalog"). Beside a basis line that
  speaks of held positions, the difference is then stated (UX-DR26) instead
  of a silent contradiction; a held-only count (J1.2 B) is not built.
  *Amended 2026-11-12 (issue 1417, board
  `mockups/ux-design-2026-11-12-sprint29/04-dq-held-first` ② A, reversing
  J1.2 A):* the count is the held securities' — `stale_quote` with
  `holding_status: :held` — and the cell links
  `/securities?dq=stale_quote&holding=held`: "19 gehaltene veraltet" (singular
  "1 gehaltenes veraltet"; English "19 held stale"), now the same set as the
  strip's basis line about held positions. The catalogue count has no place
  here, the cell being a link itself; it stands in parentheses on the
  data-quality line. In the
  178 px phone cell the sub-line wraps to two lines, and the glyph stays on
  the first: `align-items: flex-start`, the glyph `flex: none` with a 2 px
  top margin (board rule ②).
- **Basis line** under the strip (`.summary-basis`): the view, the period to
  its date, the currency, and what the quotes cell measures.
- **Pending:** each cell keeps its label and shows the value skeleton with
  `aria-busy` at the value's footprint; the strip is absent in the empty
  state, where the Overview is the wizard.

### Drift bars in the off-target rows *(issue 798)*

`.drift-bar`: a 6 px track in {colors.bg-muted} with {rounded.full} and a
1 px {colors.border} zero line at its centre; the fill grows right of the
zero line in {colors.positive} when over target and left in {colors.danger}
when under, the worst drift listed filling 45 % of the track so the rows
read against each other. Decorative and `aria-hidden`: the row's text keeps
the sign, the colour and the direction word (UX-DR7). Hidden under 560 px,
where the row is its text.

### Phone lists — two-line rows *(UX-DR27, issue 799; C3-A)*

`{components.phone-row}`: under 560 px the securities list and the
transactions history render as rows beside their tables (the table wrapper
is `display: none` there, the rows `display: none` above), a fixed
composition per surface that the column picker does not touch.

- **Securities:** logo, the name (600, wrapping) over ticker · ISIN · the
  class badge — the derived badge with the quick-assign control, or the
  control alone, where the class is not stated — the currency where the
  security carries no identifier; on the right the latest price (14 px/600)
  over the day change (12 px, signed colour), the stale marker under the
  price instead of a change computed from a stale close, "no price" over
  "—" where nothing prices the row; the kebab at the row's end. Selection
  paints {colors.selected}; a retired row dims like the table row.
  The row carries the 16 px page gutter on both sides, the gutter the
  toolbar's search field keeps, so neither the logo nor the kebab touches
  the viewport's edge; the border between rows still runs edge to edge
  (issue 1139, Sprint 21, board `ux-design-2026-10-09/02-securities`, rule
  ④).
- **Transactions:** the month group heads stay (bg-muted band, the
  count ~~and the per-currency totals~~); each row is the date · kind label
  over the subject (security, else cash account, else depot), the signed
  amount with its currency over the size — quantity × price, the quantity
  alone, a split's ratio — and the running balance beneath while the chips
  narrow to one account; the row's kebab at its end, in a third track
  (Sprint 18 U5, H7.6). *Amended 2026-10-07 (issues 1083 and 1073, pick J3
  A):* the head carries the count alone, one line at 390 px — the sums per
  kind and currency are the filter summary's, under its basis line; the
  size prints the price with its stored digits ("12 × 41,1234"); a cash
  transfer's subject names both of its accounts, "Demo Cash → Tagesgeld",
  as the desktop Konto cell does; the subject line breaks anywhere, as it
  does in every phone list (Transactions — the target vocabulary).
- **A security's quotes** *(Sprint 18 U5, issue 1012, pick H7.1 = A)*: the
  date (`Format.date` since 2026-10-07, ISO only in English; Sprint 19 U3)
  over the source badge; on the right the close with the
  security's currency, over "stored <value>" only where a split adjusted the
  close. Two children, no kebab (Amendment 2026-10-03, the phone at 390 px).
- **Wealth's Positions** *(2026-10-07, issue 1065, Sprint 19 PR γ U4; board
  `mockups/ux-design-2026-10-04/06-phone-wealth`, pick J6 A, rule ①)*:
  `ul#holdings-phone-rows.phone-rows` (labelled "Positions") beside the
  table, one row per holding row in the table's order (depot, then name):
  the security's name (600, wrapping) over the depot's name; on the right
  the quantity with its unit word, "18 Stück" / "18 units" ("1 unit" for
  one), in the table's own digits (`Format.exact`: every stored digit, the
  reader's separators). These are the projection's default columns — Depot ·
  Security · Quantity — as a fixed composition: the column picker does not
  touch the rows, so under 560 px `#holdings-positions-wrapper` joins the
  hidden wrappers, and `#holdings-column-toggle` and its panel
  `#holdings-column-picker` join the pickers that hide (a panel opened on a
  wider window would otherwise stay open across a resize).
  Two tracks, `minmax(0, 1fr) auto`, as the trades and quotes rows: no logo,
  no kebab. A row is 59 px (79 px when the name wraps) against the table's
  32; the table it replaces was 445 px wide in a 356 px scroller, with
  "Stückzahl" starting off-screen and a swipe cutting the depot. A name two
  securities share anywhere in the table carries its identifier (Twin
  names, below).
  The pinned-name alternative (J6 B) is not built.
- **Classification rows** *(2026-10-31, issue 1158, Sprint 21 γ6; board
  `ux-design-2026-10-09/06-classifications` ③, before/after)*: a security
  row inside an open category (`li.dnd-row`, `security_row/1`) under 560 px
  of the page (`@container classifications`, the tree's container) is a
  grid of the same row, no markup moved: the name (600, wrapping anywhere)
  over "TICKER · CCY" (12 px, the "· " a pseudo-element, the currency alone
  where the security has no ticker, the "negative quantity" chip beside
  them); on the right the value (600) over the quantity with its unit word,
  "120,00 Stück" / "120.00 units" (12 px, muted; the unit is a span the
  desktop hides). The li stays the drag source — `draggable`,
  `data-drag-security`, found by `closest("[data-drag-security]")` — and on
  a phone the move is the select toolbar's "Move to category", as before.
  The list itself never wraps as a flex line (`flex-wrap: nowrap` at every
  width, found while drawing 1): the base rule's `wrap` made the column one
  line as wide as its widest row's max-content, so the rows ran to x 467 in
  a body ending at x 359, past the screen `.workspace-page` clips. Measured
  at 390 px: values in view 0 → 3 of 3; rows 29 / 30 / 30 → 47 / 67 / 48 px.
  Above 560 px the row is unchanged.
- **Rules kept:** nothing scrolls sideways; matrices and dialog tables keep
  UX-DR15's scroller; the desktop tables are unchanged.

### Wealth's Positions table — the name column's floor and break *(2026-11-05, issue 1322; Sprint 24 P1, #1366 line 3; board `mockups/ux-design-2026-11-05-sprint24-p1`, before/after)*

The accounts table's anatomy (issue 1145, `bucket-cell.card`), applied to
`#holdings-positions-table` on the desktop, so long names never push the
result columns out of the scroller.

- **The table fits its wrapper** (`min-width: 0; width: 100%` against the
  scroller's `max-content`), as the history and the contribution table do.
- **The Security column keeps a 9.5 rem floor and breaks inside its
  cell** (12 rem until Sprint 30 W2, below). Its head and its cells carry
  `cell-name` wherever the picker puts the column; the head takes
  `min-width: 9.5rem`, the cells `overflow-wrap: anywhere`, so no stored
  name moves the table's width. The floor is what
  the seven other columns of #1322's eight (Depot, Wertpapier, Stückzahl,
  Ø Kosten, Letzter Kurs, Marktwert, G&V, G&V %) leave of the 922 px
  scroller at 1200 px with the sidebar open on the review seed; the
  accounts table's 13.5 rem made the table 942 px.
- **The figures never wrap** (`white-space: nowrap` on `.num`), so the
  quantity keeps every stored digit („0,333333333333“) and an amount stays
  on one line with its currency. #1322's other remedy, a bound on the
  quantity's displayed digits, is not taken.
- **A cell's note wraps between words** („Handelspreis · 03.02.2025“,
  „ohne Wechselkurs · nicht in der Summe“). On one line they made Letzter
  Kurs 196 px and Marktwert 246 px wide; elsewhere `.cell-note` stays on
  one line. Since Sprint 30 W2 its first phrase never breaks and the note
  may reach 9 rem left under its neighbour's figure, so it is one line
  after all, and the depot is one line (the amendment of 2026-11-19, "The
  Wealth polish pass", ①).
- **Measured at 1200 px with the sidebar open:** #1322's eight columns
  went from 1,317 px of table in the 922 px scroller, G&V out of view, to
  922/922 with every column in view. The three default columns fit before
  and after. With all eleven columns picked the table is still wider than
  the scroller (1,182 px), which stays the fallback (UX-DR15). Under 560 px
  the phone rows are unchanged.

### Twin names — an identifier where two rows read the same *(2026-10-07, issue 1057; Sprint 19 PR γ U4, board `mockups/ux-design-2026-10-04/06-phone-wealth`, pick J6.2 A, rule ②)*

Two securities stored under one name — a duplicate awaiting a merge, or two
share classes the provider named alike — used to read as one row printed
twice. Where two rows of one table would read the same, each carries a
short identifier after its name; a unique name stays bare.

- **The collision key is the displayed name, over the whole table.** A
  twin is a row whose name reads the same as another row's for a different
  security; one security on several rows is never its own twin. Both tables
  decide over every row of their payload: in the contribution table a twin
  among the ten rows shown keeps its identifier while its sibling is among
  the hidden ones. The Positions table has one row per depot and security,
  but the depot is no tie-breaker: two depots' names may read the same (two
  names that differ only by a doubled space are two names to the account
  guard and one to a reader), and the Depot column can be switched off in
  the picker. So one name held by two securities in two depots is a
  collision there too, and one security held in two depots is not — its
  rows carry no identifier.
- **"Reads the same" is the name as a cell shows it:** Unicode NFC, and
  every run of whitespace one space with the edges trimmed, so a decomposed
  "Müller AG" and a doubled space collide with the plain name
  (`SecurityNames.display_key/1`). *Amended 2026-10-07 (the PR γ closing
  act, edge-case hunter #3):* a no-break space (U+00A0), a figure space
  (U+2007) and a narrow no-break space (U+202F) count as a space, because a
  cell prints them as one and `String.split/1` keeps them inside a word: a
  name pasted from a web page or a PDF, "Lumen Werke AG" with a no-break
  space, rendered as the twin of the plain name with no identifier on
  either row. Nothing more is folded: the import's
  `SecurityResolver.skeleton/1` also lowercases, applies NFKC and folds
  Cyrillic and Greek lookalikes, which is "looks alike" for its at-risk
  check rather than "prints the same"; here case stays significant.
- **The chain is ISIN, else WKN, else the number.** Within a colliding name
  the identifier is the first of ISIN and WKN that every twin carries and no
  two twins share (an empty value counts as absent); failing both, each twin
  takes "Nr. <id>" / "no. <id>", the precedent of the security merge
  preview's "Split am … · Nr." and the pickers' own last step. One twin
  with only an ISIN and another with only a WKN therefore both take their
  number. The depot cannot be the last step: depot names may read the same,
  the Depot column can be hidden, and the contribution table has one row
  per security. *Amended 2026-10-08 (issue 1154):* the engine's contribution
  row carries the WKN, so the contribution table runs the same chain; the
  API's contribution payload does not carry it.
- **Anatomy** (`.twin-id`, rendered by
  `PortfolixirWeb.SecurityNames.twin_id/1`): after the name, a word space
  and a ~~6 px~~ 2 px margin from it, inside the name's own cell or
  `.phone-row__name`; {colors.text-muted},
  `--font-mono`, 12 px, weight 400, `white-space: nowrap` — the identifier
  voice of the securities list's row, quieter than the name, so it reads as
  a tag on the name and not as a second name. A visually hidden "ISIN" /
  "WKN" before the value tells a screen reader which identifier it is. The
  separating spaces are real spaces in the normal flow, never inside the
  hidden span, whose absolute position collapses the spaces at its edges:
  one before `.twin-id`, so the name may wrap before the identifier and the
  text never runs together, and one between the hidden label and the value,
  so the row's text reads "Juniper Rail AG ISIN XS…". On the screen the
  second space collapses into the first, so a word space and the ~~6 px~~
  2 px margin separate the identifier from the name. A number names itself
  and has no hidden label. Both tables, at both widths. *Amended 2026-10-07
  (the PR γ closing act, design critic #2):* the board draws a 6 px gap
  between the name and the identifier, and the word space is part of it.
  A 6 px margin on top of the space measured 9.8 px on the desktop and
  10.9 px on the phone, and an identifier wrapped onto a line of its own
  hung 6 px in. With the space kept and a 2 px margin the gap measures
  5.8 px at 1200 px and 6.9 px at 390 px, and a wrapped identifier hangs
  2 px in.
- **One rule, one module.** `SecurityNames.put_twin_ids/2` decides it for
  both tables, beside the pickers' `SecurityNames.tags/1`, whose own chain
  (ISIN, ticker, number) is unchanged: a picker lists the catalog, a table
  reads its payload.
- **Not here:** the ISIN on every row (J6.2 B) — twelve mono characters on
  each row, nothing for twins without an ISIN, and a copy of the picker's
  ISIN column. ~~The surfaces the pass did not name — the contribution's
  unvalued note, the allocation tree and its flat positions, the history,
  the trades, the Overview, Risk — print the name alone until a story names
  them.~~
- **The surfaces now covered** *(amended 2026-10-31, issue 1155, Sprint 21
  board `mockups/ux-design-2026-10-09/08-shared-copy`, pick N14 = A, the
  tables)*: the transaction history's security cell and its phone row
  (decided over the loaded history, so a filter never adds or removes a
  tag; `SecurityNames.twin_id_map/2`), Cash flow → closed trades (the table
  and its phone rows), Wealth's allocation tree position rows, its
  unassigned positions and the flat positions (decided over every position
  of the allocation), and the Overview's "Closed trades" card (over the
  trades it lists). Under 560 px the tree's position names wrap in the flat
  positions' 9 rem share, so the tag is never under the pinned Drift column
  (the γ closing act, DD-S4). A payload that carries a security's id and
  name but no
  identifier reads the twins' ISIN and WKN from the catalog in one query,
  and only where two names collide (`SecurityNames.put_catalog_twin_ids/2`).
  The security's Trades tab lists one security and is unchanged. The
  sentence rule (a note that lists names tags a twin the way the table does,
  N14 A's note half: the contribution's unvalued note, Wealth's missing-rate
  note, the Overview's and Income's excluded sales) is not built yet; those
  notes print the name alone.
- **Twin accounts carry their portfolio** *(amended 2026-11-02, issue 1333,
  Sprint 22 board `mockups/ux-design-2026-11-01-sprint22/03-drawer-import`,
  section ⑤; the plan's D-9 finding for U2)*. Account names are unique per
  portfolio, not across portfolios, so two portfolios may each hold a
  "Coupon-Cash" and a "Coupon-Depot". Where an account's name reads the
  same (`SecurityNames.twin_key/1`) as the name of an account of its kind
  in another portfolio, the account carries its portfolio's name; a cash
  account and a depot are two lists, and two same-printing names in one
  portfolio carry nothing, because their portfolio tells nothing apart (the
  import's and the merge flow's own tags, G4b, do that). Decided over every
  account of the instance (`AccountNames.portfolio_tags/3`), so an account
  reads the same on every surface whatever the surface lists.
  - **Anatomy** (`.twin-id.twin-id--portfolio`, rendered by
    `PortfolixirWeb.AccountNames.portfolio_tag/1`): the twin tag above —
    its spacing, the real word space before it, the muted 12 px weight 400
    and `nowrap` — with a visually hidden "Portfolio" before the name, which
    is set in the text's own font (`font-family: inherit`): a portfolio's
    name is a word, not an identifier. Reads "Coupon-Cash Portfolio
    Anleihen" to a screen reader.
  - **Where:** the Accounts page's depot and cash account names (a pair's
    rows, a shared cash row, a lone cash account); the history's Konto
    chips, in the row and the phone sheet; Wealth's cash table. A select's
    option cannot hold markup, so the booking drawer's depot and cash
    account options, and the edit drawer's disabled account facts, write it
    as text after a middle dot: "Coupon-Depot · Anleihen (Coupon-Cash)",
    "Coupon-Cash · Anleihen (EUR)" (`AccountNames.with_portfolio/3`).
  - **Not here yet:** the history's Konto column and the import preview's
    lists print the account's name as before (the preview tells same-named
    accounts of one portfolio apart by G4b's tags) until a story names them.

### Phone filter sheet *(C4-B, issue 800)*

`{components.filter-sheet}`: under 560 px the D2 chip row is hidden and one
**Filter (n)** pill in the toolbar carries the count of active chips; it
opens a native `<dialog>` at the viewport bottom — the row menu's
bottom-sheet mechanism — with the families stacked under their names
(Holding, Data quality, Currency, Asset class, Changed since), the
More-filters builder in flow, and **Reset** / **Done** at the foot. The
chips are the row's own markup rendered a second time, so a chip in the
sheet applies at once and the count follows; the ModalDialog hook moves
focus in, closes on Esc and returns focus to the control. Above 560 px the
control is absent and the row is unchanged.

### Booking drawer *(C6-C, issue 803)*

`{components.booking-drawer}`: the Transactions page opens on the history;
**Record transaction** in the history's section head opens the booking form
as a side drawer in the securities detail pane's shape — `.detail-pane`'s
panel with a head (title, one-line basis, close control) — placed beside the
history as the second column of a `minmax(0, 1fr) minmax(320px, 380px)`
grid, sticky under the top bar, opened non-modally so the history stays
readable and scrollable. Under 720 px the same dialog opens modally as a
bottom sheet (full width, 88 vh maximum, the modal backdrop tints). The
fields stack — type, date, the depot the booking books to, security — with
quantity and price paired on one row, costs and note behind one disclosure,
the sell-lot preview beneath. The disclosure opens itself when a fee or a tax
is refused, and it stays open, by whoever opened it, while the operator types:
LiveView drops an `open` the server did not render on the next patch, so the
`DisclosureState` hook remembers the toggle and restores it (#869 review
round). The foot carries **Record transaction**
(primary) and **Cancel** (ghost). Recording closes the drawer; Cancel and
Esc discard the draft; focus returns to the control. Built for creating a
booking and shaped — one panel, stacked, pre-fillable fields — for the edit
view (#809) to reuse. The holdings table left the route: it duplicated
Wealth → Holdings. *Amended 2026-10-31 (Sprint 21 α6, pick N12 = A):* the
drawer also books and corrects the seven one-amount cash kinds in a cash
form of its own; see "Amendment 2026-10-31 — The booking drawer books the
one-amount cash kinds".

### Securities detail overview — a reading surface *(C7-A / A8, issue 804)*

The detail pane's first tab reads. Its main column carries the six figures in
a `{components.stat-card}`-quiet grid of three by two — two per row under
720 px, the grid's own phone rule, which the reading surface's three-column
rule outranked until Sprint 18 (U5, issue 1050) — (latest price with its
date or the stale marker, day change, the one-year price return, then the
held quantity with its depot, the position's value and the unrealised result
with its percentage), the neighbouring tab's price chart at 200 px without
its toolbar, and a `.summary-basis` line naming the quote feed, the asset
class, the assigned category of a custom tree and the WKN and exchange the
pane's header does not carry — every one of them a word, never a stored
constant (#785). Beside it, two `{components.panel}` cards: the thesis state
derived from the research log (ADR-0044 §7) with its status badge and a
control that opens the Research tab, and the personal note, which shows a
field only after **Add** or **Edit**. Under 900 px the cards fall under the
main column. **The tab renders no input element until an edit affordance is
used** — the progressive-disclosure rule stated as a testable property. The
master data moved whole into the existing security dialog, opened by an
**Edit** control in the pane's header (which wraps rather than overflowing on
a phone), so creating and editing a security are one form in one place.

*Amended 2026-12-12 (Sprint 40 S1 and S3; issues 1525 and 1528; board
`mockups/ux-design-2026-12-12-sprint40/02-depot-ohne-einstand`, ② A;
ADR-0047's amendment of 2026-12-12, points 1 and 4):* two of the six
figures gain a form for a figure they cannot fully state.

- **„1J“ without a recent close** (`data-role="overview-1y"`, S1):
  a security whose newest close does not lie after the window's start
  (365 days back) has no one-year return, and the tile prints the bare
  „—“ every missing figure prints, never „0,0 %“. The securities list's
  „Performance 1M“ and „Performance 1J“ cells print the same „—“ (30 and
  365 days back), one form for a security with no year of closes and one
  whose closes stopped; before, the first was an empty cell.
- **A partial total** (S3): „Bestand“, „Wert“ and „Unrealisiert“ read the
  Ledger's total the „Bestände“ tab's „Gesamt“ row prints (the
  amendment of 2026-11-01 above, as amended on 2026-12-12). Where the
  total leaves a depot out, the figure stands and a muted sub-line
  (`.overview-metric__sub`) names what it counts: „1 von 2 Depots, ohne
  Depot Süd“ (English "1 of 2 depots, without Depot Süd"). Under
  „Unrealisiert“ it takes the place of „gegen den Durchschnittseinstand“,
  after the percent: „+100,00“ over „+10,0 % · 1 von 2 Depots, ohne Depot
  Süd“, the percent over the cost of the depots counted. No depot
  sub-line stands under „Wert“: the price is one per security, so the
  value counts every depot or reads „—“. A security with no price reads
  „—“ under „Wert“ and „Unrealisiert“ without the depot sub-line (the
  closing act of Sprint 40); the „Bestände“ tab's note says that no price
  is known. More than three depots read as three names and the rest
  counted: „Depot A, Depot B, Depot C und 2 weitere“. A security with a
  price and no depot that has a cost reads „—“ under „Unrealisiert“ with
  the same sub-line.

### Custom range popover *(C5-A, issue 801)*

`{components.period-control}`'s "Custom range…" stays the D5 disclosure —
same summary, same chevron, same labelled ISO pair, same validation — but
its body is a popover anchored to the trigger (`.period-popover`: absolutely
positioned below the summary, right-aligned to it, 300 px,
{colors.bg-elevated} on a 1 px {colors.border} with {shadows.md}; under
720 px it left-aligns to the trigger). Inside: the
from/to pair on one row with an en dash between the fields, the walked
calendar years as `{components.filter-chip}` chips (one per year with data;
a chip applies on click), then a foot with **Cancel** (ghost) and **Apply**
(primary). Opening it changes nothing in the flow: the section heading, the
period tokens and the chart keep their bounding boxes. Esc and Cancel close
it and return focus to the summary; an applied range or year closes it and
echoes into the segmented group as the D5 custom chip (a year reads as its
number); a refused range keeps it open with the violation on its field. The
securities detail chart's custom range takes the same treatment.

### Classification tree rows — columns *(C8-A, issue 805)*

One head above the tree (`.tree-head`: {colors.bg-muted} band, 11 px
weight-650 uppercase in {colors.text-muted}) names the figure columns —
Category · Positions · Value · Cost · Result — and every category row
(`.cat-summary`) is the same grid: the disclosure marker, the name cell
(swatch, name, description, and the "+N without holdings" count as a muted
0.72 rem suffix), then four right-aligned tabular columns of 4.5 / 7 / 7 /
7 rem and the actions. The name column absorbs the indent of nested
categories, so the figures line up at any depth. ~~An empty category prints
"—" in each figure column;~~ the result cell stacks the signed amount over
its signed percentage, in the sign colours. *Amended 2026-10-07 (the closing
act of Sprint 19 PR γ, the design critic's fifth and the edge-case hunter's
eighth finding):* "Positionen" prints its count, 0 included, because a count
is always computable — under a view that holds none of a category the whole
row used to turn to dashes; "Wert", "Einstand" and "Ergebnis" print
{components.value-slot}`.not-computable`'s dash (`.cat-na`: {colors.text-muted},
weight 400), which stood at the figures' 500 and 600 in the text colour, as
do Unsorted's "Einstand" and "Ergebnis". The percentage is the house form,
the sign and "%" glued on ("+13,7%", γ n12; it was the spaced "+13,7 %"),
and the cell's sign colour is the displayed figure's (`Format.displayed_sign/2`,
U2's rule): a result that reads 0,00 is unsigned and `is-flat`, never in the
gain colour. Under 560 px the row keeps the
name, the value and the result; positions and cost stay in the cells' titles
and on the desktop. **Under 560 px the row lies on two lines** *(issue 873,
pick G8 = A of board `ux-design-2026-09-24/08-classification-detail`)*: the
marker, the swatch (which never shrinks), the name — allowed to wrap — and its
"+N without holdings" on the first, the actions at its end; the value and the
result on the second, in their own columns under the head. With the page's
16 px gutter, one line left the name some 70 px and cut it to a few letters;
two lines give it the row's width, which is UX-DR27's phone row applied to the
tree. On the desktop the row is one line as before. *Amended 2026-10-31
(issue 1165, Sprint 21 γ6; board `ux-design-2026-10-09/06-classifications` ①,
pick N17 A):* **the two-line row, and the dropped "Positions" and "Cost", hold
up to 720 px**, where they held to 560 px: between 561 and 720 px the one-line
row left the name column 33 / 4 px at 600 px (level 1 / level 2, "Eu…", "D")
and drew the head's "Kategorie" 30 px into "Positionen". Under the rule the
name has the row's width there (486 / 457 px at 600 px). Both blocks are a
container query on the page (`.classifications-detail { container:
classifications / inline-size }`, `@container classifications (max-width:
720px)`), so they follow the room the tree has, not the viewport: with the
sidebar open, 901 to about 940 px of viewport gives the tree less room than
721 px without it (name 103 / 74 px at 901 on one line), and that band lies
on two lines too, the N15 A pattern. The unassigned notice is the attention data note it
became with issue 791; the result's basis is a `.summary-basis` line with
the full ADR-0041 sentence behind its ⓘ.

*Amended 2026-10-06 (#1048, Sprint 19 PR α M5; board
`mockups/ux-design-2026-10-04/10-category-results`, pick J10.2 A).* Every
scope of the category result, "Alles" included, is in EUR. A member whose
cost was not paid in EUR is left out of "Einstand" and "Ergebnis". It is
never converted through the hub, which would state a cost nobody paid.

- **The basis line names the currency first**: "in EUR · Ergebnis: heutige
  Zusammensetzung, keine Periodenrendite". The currency is the result's
  `base_currency`, never assumed. The view's name that J10 puts before it
  ("Ansicht Langfrist · in EUR · …") belongs to PR γ U7 and is not built
  with this record. *Built 2026-10-07 (U7, the amendment below).*
- **The note on left-out members.** One `attention` {components.data-note}
  (`data-role="category-result-excluded"`) stands between the basis line and
  the tree head, 0.5 rem below the line (board rule ②). Its `role="status"`
  region renders whenever the result has loaded, empty when nothing is left
  out, so a note that arrives in it is announced. For one member it is one
  sentence: "1 Position ist in
  „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr Einstand nicht in EUR
  bezahlt wurde: Harborline Freight Inc (Plattformen), Einstand 1.500,00
  USD. Im „Wert“ ist sie enthalten."
  - The name is in `<bdi>`, and the category is the one the member is filed
    under, as the tree on screen names it.
  - The native cost goes through `Format` as money: two decimals in German
    form, the code after the amount, never converted (UX-DR25 clause 2). A
    security held in a EUR and a non-EUR portfolio leaves whole (ADR-0041
    §4) and lists one amount per currency, EUR first: "Einstand 1.000,00 EUR
    + 1.500,00 USD". Its sentence then says the cost "nicht nur in EUR"
    was paid.
  - Every excluded member is named, whatever its reason. A member with no
    usable price, no cost derivable from its bookings, no cost in its
    portfolio's base currency or no stored exchange rate gets its reason in
    words instead of a cost ("Dark AG (Kern), kein brauchbarer Kurs.").
  - "Im „Wert“ ist sie enthalten" (plural "sind sie enthalten") is said of a
    member exactly when the valuation the "Wert" column reads gives it a
    value, whatever its reason (UX-DR26). A USD member with no stored rate,
    whose row prints "—", is never said to be in it; ~~a member with no quote,
    which "Wert" reads at its trade price, is~~ *(since #1368, below, such a
    member is not left out at all)*.
  - No button, because there is nothing to fix here (clause 3). Nothing
    excluded, no note: UX-DR2 has no all-clear.
- **Past one member the note becomes a count and a disclosure.** It states
  the count ("3 Positionen sind in „Einstand“ und „Ergebnis“ nicht
  enthalten."), with the currency's reason when it is every member's. Then
  it says how many of them "Wert" holds: "Im „Wert“ sind sie enthalten."
  for all of them, "1 davon ist im „Wert“ enthalten." for some, nothing for
  none. The members follow in a
  `details.perf-table-disclosure` ("Die 3 Positionen") as the trades facet's
  unmatched-sells `.excluded-list`: name · category · native cost (`.num`)
  or reason, sorted by name. **Under the count without a reason** (the
  members are out for different reasons), a cost line carries its own, as
  a reason line does *(closing act of PR α, UAT)*: "Einstand 1.500,00 USD,
  nicht in EUR bezahlt", and "Einstand 1.000,00 EUR + 1.500,00 USD, nicht
  nur in EUR bezahlt" for a member whose costs include EUR — the
  one-member sentence's distinction. Only each amount of such a line is
  `.num`, which keeps it unbroken; the rest of the line wraps, so it reads
  whole inside the note at 390 px instead of running past its edge
  *(closing act's screenshots)*. Under the count that names the currency
  for every member, the line keeps the cost alone, one `.num` cell, unless
  it is a cost in two currencies, which wraps between its amounts the same
  way; the one-member sentence is unchanged.
- **`.cat-result-partial`**, the row's "1/2", has its rule (board rule ③):
  the percentage's size (0.72 rem), weight 500, {colors.text-muted}. It used
  to print as a bare third line in the result cell's own size and colour.
  Its reason stays in the title. Board ③'s comment also asked for words
  beside the count on the desktop; they are not built, and the count stays a
  bare sub-figure, because the note above now names each left-out member
  with its reason.

*Amended 2026-10-07 (#1091's screen half, Sprint 19 PR γ U7; board
`mockups/ux-design-2026-10-04/10-category-results`, pick J10 A).* The
screen's one scope is the active view, and every figure, the plan editor and
the basis line read it.

- **The controls row.** Under the detail head, before the plan editor, a
  `.workspace-section--controls` row (issue 790's row) holds
  `PortfolixirWeb.ViewSwitcher`, unchanged from Wealth: the chips with no
  prefix, "Ansichten" as a quiet link (D4), the plan dot, the active-view
  line and its ⓘ. The default-view control stays Wealth's. **The dot means
  something narrower here** *(review round)*: a view in which this tree has
  a plan — the plan the editor below shows, active or draft
  (`Targets.plan_views/2`); a portfolio-wide cash target alone is not one,
  so the dot and the editor never contradict each other, and the chip's
  title ("Hat einen Soll-Plan für die aktuelle Klassifizierung") reads true.
  Wealth's dot keeps the allocation engine's definition. The row shows on
  every tree, built-in ones included, which have no editor. A chip is a
  navigation through `ViewScope`, so a view picked here is the active view on
  Wealth too, and the other way round. Wealth's no-plan hint deep-links with
  `?view=`; the screen reads no `?soll_view=`.
- **Every figure of a row follows the view.** "Positionen", "Wert" and the
  security rows read the view's positions the way the view valuation narrows
  them (ADR-0018), in EUR; "Einstand" and "Ergebnis" read the view's category
  result (`CategoryResult.for_view/3`), the read `GET
  /api/v1/views/:view_id/category-results` serves. Under "Alles" the row reads
  every portfolio, as before (`for_all_portfolios/2`, `GET
  /api/v1/category-results`). Scoping only the result would put two scopes
  in one row.
- **The editor's scope text.** The plan editor's select goes. Its head is
  "Soll-Plan" with, at its end, `.soll-editor__scope` "für Ansicht
  Langfrist" (board rule ①: 0.9 em, {colors.text-muted}, the picker label's
  voice) — "für Ansicht Alles" with no view — and it edits that view's plan.
  The copy picker lists the no-view plan as "Alles". The editor speaks the
  switcher's words, "Ansicht" and "Alles", never "Sicht" and "Gesamt", and
  Wealth's no-plan hint now does too ("Kein Soll-Plan für diese Ansicht").
- **The basis line names the view, then the currency**: "Ansicht Langfrist ·
  in EUR · Ergebnis: heutige Zusammensetzung, keine Periodenrendite"
  ("Ansicht Alles · …" with no view). The view's name is stored text, in
  `<bdi>` (H8.8). The sentence is one span, so the line's flex row wraps it
  as text, and a no-break space before each " · " holds the "·" to the word
  before it: no line starts with one, however long the view's name
  *(review round)*.
  *Amended (Sprint 21 α11, issue 1212):* the line's ⓘ says what "Einstand"
  counts: "Der Einstand ist, was die Anteile ohne Gebühren und Steuern der
  Käufe gekostet haben, das Ergebnis also vor ihnen; der Einstand eines
  abgeschlossenen Trades enthält sie." (English "Cost is what the shares
  cost without the buys' fees and taxes, so the result is before them; a
  closed trade's cost includes them."), after its composition sentence. The
  figures do not change; the read's `basis_note` and the holdings and trades
  reads' `computation_basis.fees_and_taxes_in_figures` say the same.
- **A view that matches no account** says so under the controls row, in
  Wealth's hint and words (`data-role="view-matches-nothing"`), instead of
  leaving every row at "—" without a reason *(review round)*.
- **The note on left-out members** (M5's, above) follows the view with its
  result: one sentence for one member, the count and a disclosure past one.
  It names only what the view's figures leave out.
- **"+N nicht in der Ansicht".** Under a view, the `.cat-without-holdings`
  slot counts the members the view holds none of — held in an account
  outside it, or no longer held at all — as "+2 nicht in der Ansicht"
  (title "Zugeordnete Wertpapiere ohne Position in dieser Ansicht, vom Filter
  ausgeblendet"), hidden under "Nur aktuelle Positionen" as "ohne Bestand"
  rows are. Under "Alles" the slot reads "+N ohne Bestand" as before. One
  slot, not two: both kinds are not in the view, and a second suffix would
  crowd the name on the phone's first line. **The name cell wraps at every
  width** *(review round)*: `.cat-summary .cat-name` takes `flex-wrap: wrap;
  row-gap: 0`, and the swatch `flex: none`, outside the 560 px block too, so
  the suffix stands beside the name and drops under it when both do not fit.
  It used to cut the name to "Sta…" at 768 and 1024 px and collapse the
  swatch at 768 px. **"Nicht zugeordnet" follows the view the same way**: it
  counts and values the unsorted positions the view holds and puts the rest
  in the same slot; ~~under "Alles" it is what it was, every unsorted security
  whatever the toggle~~. *Amended 2026-10-07 (the closing act of PR γ, the
  edge-case hunter's seventh finding; the coordinator's decision):* it
  honours "Nur aktuelle Positionen" in every scope, as the categories do.
  Under "Alles" with the toggle on, the unsorted securities no longer held
  drop into the same slot, "+12 ohne Bestand", and the count and the value
  are the held ones' — one data set read "+12 nicht in der Ansicht · 27"
  under a view that includes every account and "39" under "Alles", and now
  reads "+12 ohne Bestand · 27" there. With the toggle off both list every
  unsorted security, with no slot. *Amended 2026-10-07 (cascade layer 2 of
  the closing act):* the slot's title is Unsorted's own, "Nicht zugeordnete
  Wertpapiere ohne Bestand, vom Filter ausgeblendet" ("Nicht zugeordnete
  Wertpapiere ohne Position in dieser Ansicht, …" under a view); it carried
  the categories' "Zugeordnete, nicht mehr gehaltene Wertpapiere", wrong
  twice, because these securities are unassigned and some were never held.
  The assignment nudge still counts every unsorted security, which is what
  the row it links to shows: its visible securities plus its slot (21 + 12 =
  33 on the demo).
- **`.cat-result-partial`** keeps M5's rule above, unchanged.
- **A view deleted while the page reads it** degrades the screen to "Alles"
  with Wealth's notice ("Die gewählte Ansicht existiert nicht mehr — es wird
  Alles angezeigt."), never an error. A view deleted after the page loaded
  is noticed before a plan write: "Plan anlegen", "Plan speichern" and "Plan
  löschen" degrade the screen the same way and write nothing *(review
  round)*. *Amended 2026-10-07 (the closing act of PR γ, the edge-case
  hunter's fourth finding):* the write answers with a refusal, the page's
  result, beside the notice — "Die Ansicht „Langfrist“ wurde inzwischen
  gelöscht; es wurde nichts gespeichert." ("… kein Plan angelegt.",
  "… nichts gelöscht.") — because the typed weights gave way to the plan of
  "Alles", and the muted notice alone did not say they were not saved.

*Amended 2026-11-02 (#1368, Sprint 23 R3; board
`mockups/ux-design-2026-11-02-sprint23/02-money`, frame ①c; ADR-0010).*
"Einstand" and "Ergebnis" value a member by the rule "Wert" and Wealth use:
its latest quote, without one its last own trade price. A category's figures
therefore add up to Wealth's for the same positions; before, a member
without a quote stood in "Wert" and was left out of the other two.

- **The member's value names its price source.** A security row valued at
  its trade price carries `<small class="cell-note">zum Handelspreis</small>`
  ("at trade price") inside `.row-value`, before the figure:
  `.row-value .cell-note` is 11 px, weight 500, {colors.text-muted}, 6 px
  before the figure, unbroken. A quoted row carries none, and a row with no
  value ("—") never names a source.
- **The basis line closes on the price rule**: "Ansicht Langfrist · in EUR ·
  Ergebnis: heutige Zusammensetzung, keine Periodenrendite · Kurse: der
  neueste, ohne Kurs der letzte eigene Handelspreis" ("prices: the latest
  quote, without one the last own trade price"), the clause in the same span,
  held to the word before it by a no-break space like the others.
- **The note on left-out members** keeps only the members no rule can value
  or whose cost cannot be stated; a member with neither a quote nor a trade
  price reads "kein brauchbarer Kurs" and has no value in "Wert" either, so
  the note says nothing of "Wert" for it. On the demo seed the note drops
  from 19 positions to 3.
- The read's API payload names the same rule (`basis_note`) and each
  position's `price_source` and `price_date`.

## Amendment 2026-09-23 — Wealth → Risk, the surface ADR-0047 §9 assumed *(Sprint 14 D-2, pick E1-A)*

Board: `mockups/ux-design-2026-09-20/01-wealth-risk-surface` (variant A, the
recommendation, adopted by the planning PR's merge without a comment changing
it). Built by Sprint 14 Lane A4 as `PortfolixirWeb.RiskLive` at `/risk`.

### Placement

A **sixth Wealth area tab**, "Risk" / "Risiko", after Tax, with its own glyph
(`:shield`, not used elsewhere, so no glyph carries a second meaning). The tab
row's shipped overflow form (D6 above: scroll-snap, the right-edge mask,
`flex: none` on the tab) carries it; nothing in `.area-tabs` changed. The
sidebar keeps Wealth current on `/risk`.

### Anatomy, top to bottom

1. **Portfolio metrics** — four `.stat.stat--compact` cards in the KPI band's
   supporting grid (`.kpi-band__support`: four columns, pairs under 720 px):
   volatility (annualized, one year), maximum drawdown (the peak → trough dates
   and the recovery date or "not recovered" as the sub-line; the value in the
   danger colour when negative), risk-adjusted return (the risk-free rate and
   "return per unit of risk" as the sub-line), correlations (the highest
   computed pair and how many pairs computed). The page reads the **365-day**
   window; the API carries all three.
2. **The refused state** is the Value slot's not-computable form
   (`strong.stat-empty`): "not computable" with **"n of required
   observations"** as the sub-line (#838), never a dash and never a number. A
   risk-adjusted return over a volatility of exactly 0 is "undefined —
   volatility is 0", which is a different statement from "short of data".
3. **Basis line** (`.summary-basis`) under the cards: the flow-adjusted TTWROR
   factors, the base currency, `√365`, the gap rule, the conversion of the
   matrix (UX-DR26: the limit is stated on the surface), and how many of the
   largest names the correlations run over — the number the answer carries
   (`correlations.leading_names`), never a constant of the page, because the
   matrix is bounded below the list's maximum length (E25 S4, board
   `ux-design-2026-09-24/11-security-visible-states`, part 3).
4. **Largest single names** — a `.data-table`: security, asset class, value
   and weight as `.num` columns, and a **threshold** badge that names the
   threshold rather than pronouncing on it: "above 10 %" (`.badge--danger`,
   the stock hard line), "above 7 %" / "above 25 %" (`.badge-warning`),
   "below 7 %" / "below 25 %" (`.badge--neutral`).
5. **Concentration (HHI)** — one `.stat--compact` card: the value with its
   band as the value suffix, a decorative `0–10000` track tinted at the band
   cutoffs (`.risk-hhi__track`, `aria-hidden`) with a marker at the value, and
   the cutoffs spelled out as the sub-line.
6. **Asset-class caps** — the violations, or the empty-state sentence "No cap
   configured — there is nothing to exceed", which also says caps are set per
   request over the API (the surface does not configure them).
7. **Correlations** behind the chart-as-table disclosure
   (`details.perf-table-disclosure`, **closed by default** — #807's
   precedent): pair, correlation, observations `n / 60`, and the names left
   out for want of a rate path.

### What the surface does not carry

No recommendation, rating, signal or action — ADR-0047 §7; the threshold
badge is the lens's own arithmetic. No rebalancing hint (ADR-0023 permits one;
this surface does not build it). No cap editor.

### Checked at 390 px

The four cards pair up (two columns) rather than stacking, as the KPI band's
support tier does; the longest refused sub-line ("6 of 20 observations") fits
the half-width card. This is the one thing the board could not settle, and the
design critic checks it on a real render.

## Amendment 2026-09-24 — Wealth → Risk: the operator's own rules *(Sprint 15 pick F1-A, ADR-0049 §9)*

Board: `mockups/ux-design-2026-09-23/01-policy-rules-surface` (variant A, the
recommendation, adopted by the planning PR's merge without a comment changing
it). Built by Sprint 15 Lane A4 in `PortfolixirWeb.RiskLive` and
`PortfolixirWeb.Risk.PolicyRuleDialog`.

### Placement

A section **"Own rules" / "Eigene Regeln" at the top of Wealth → Risk**, above
the portfolio metrics. A finding is most legible next to the figures it
judges, and the question a rule answers — "am I inside my limits?" — is the
question the tab exists for. No seventh area tab, no Overview card (variants
B and C of the board).

### Anatomy, top to bottom

1. **Section head**: the title with a muted count per state
   (`.section-head__meta`: "1 breached · 1 undetermined · 3 met") and a
   secondary "New rule" button.
2. **Findings table** (`.data-table.policy-findings-table`), sorted breached,
   then undetermined, then met; hard before warning within a state. Columns:
   - **Rule**: the name as a **link at rest** (`.policy-rule__name` on
     `.link-button`: accent colour and underline without hovering, bold, the
     focus ring; `.link-button` carries none of the base button's shadow,
     radius or 34 px floor, only the 44 px under a coarse pointer) that opens
     the edit dialog — *amended 2026-09-25 by pick G7-A, below; it was a quiet
     button in text colour, underlined on hover only* — and under it the rule's
     **words** (`.policy-rule__words`: measure and window · subject · kind ·
     severity). A built-in tree's category reads in the page's language
     (`ClassificationName.category/2`), never its stored English name;
   - **Measured** and **Line** as `.num` columns, on the measure's own scale:
     weight and volatility `12.4 %`, drawdown `-12.0 %`, drift `-1.2 pp`, HHI
     `6,800`; a band's line reads `lower … upper`. Negative figures carry the
     hyphen-minus every other figure in the app carries (the board drew U+2212;
     the spec follows the app, closing act F30). A value and its unit are
     joined by a non-breaking space, so a narrow cell breaks a band only at
     `…`. **Below 720 px** the Line column steps aside and the line rides
     under the measured value (`.policy-rule__line-sub`, "Line 30.0 %");
   - **State**: a badge — breached `.badge--danger` (hard) or `.badge-warning`
     (warning) carrying the signed distance ("breached · +2.4 pp"), met
     `.badge--neutral`, undetermined **`.badge--undetermined`** (transparent,
     muted text, a dashed strong border) with the reason under it
     (`.policy-rule__reason`): for a refused metric "n of required
     observations", else the reason in words ("no active plan", "no target in
     the plan", "nothing to weigh", …).
3. **Basis line** (`.summary-basis`): evaluated on read, the date, the view's
   steerable basis; undetermined is never met; a finding does not say what to
   do (UX-DR26).
4. **Retired rules** behind a closed chart-as-table disclosure
   (`details.perf-table-disclosure#policy-rules-retired`): each name opens the
   same dialog, with its period and last line beside it.

The lens's **Top-N** section below is retitled "Largest single names ·
generic thresholds, not policy rules", and its column "Generic threshold", so
a weight that carries both an operator's breached rule and the lens's "above
10 %" reads as two statements — never as one mechanism (ADR-0049 §7).

### The dialog

A native `<dialog>` (UX-DR9), one component for create and edit:

- **Fields** in `.form-grid`: name (on create and on edit — *amended
  2026-09-25, G7-A:* the context view is the rule's identity, the name is its
  label), measure, subject, the plan's classification
  (only for the drift of a security), window (only for volatility and
  drawdown), kind, the line (or "From"/"To" for a band) with the measure's
  unit in its label, severity, "In force from" (the ISO text input, UX-DR19),
  a note across the full width (`.form-grid__wide`). The **subject control
  follows the measure**: its options are exactly the ADR-0049 §2 matrix, so
  the form cannot submit a pair the record refuses.
- **Editing is a new version, said before saving**: "Saving creates version
  N. Version M (10.0 %) is in force since … and stays readable." The version
  list (`ol.policy-rule-versions`) is open under it.
- **Footer**: a spacer (`.modal-footer__spacer`) separates the confirmed
  destructive action on the left — "Retire rule", or "Delete rule" for a rule
  none of whose versions has been in force — from Cancel and the primary
  "Save new version" / "Save rule". Below 480 px the destructive action takes
  a row of its own at the start and the pair wraps under it, so no label
  breaks over two lines (board 07); without it the footer stays one row.
- A version that only started today ends **tonight** when retired; the
  confirmation and the version note say so rather than pretending it is gone.

### What the surface does not carry

No action, quantity or suggestion on a finding (ADR-0049 §6; the API payload
is walked for it by a meta-test). No push, no digest. The lens's per-request
caps are not configured here, and the two mechanisms do not read each other.

## Amendment 2026-09-24 — The booking drawer's cross-currency settlement *(Sprint 15 pick F3-A, issue 395)*

Board `ux-design-2026-09-23/03-settlement-inputs`, variant A, as built.

- **Shown only when it is required.** The block appears in the booking drawer
  when a buy or sell's security currency differs from the chosen depot's cash
  account, directly under the quantity/price row, and nowhere else. A booking
  in one currency carries no empty settlement fields (variant B's cost).
- **Anatomy.** A `fieldset.settlement-fieldset`: accent border, the
  `--color-accent-soft` tint, `--radius-md`. Its legend is the block's heading
  *inside* the box (floated, so it does not straddle the border): "Settlement in
  EUR" in the accent at 600, then "· security in CHF, account in EUR" at 400.
  Two fields in `.form-grid` — the settlement amount in the account currency and
  the rate "EUR per CHF" — then one `.form-help` paragraph without the help
  box's padding, carrying where the suggestion came from ("suggested from the
  stored exchange rates on or before 2026‑09‑13", or "no stored exchange rate …
  enter the settlement amount from the broker statement") and the guard in one
  sentence, so its 422 never surprises. ~~The ISO date in running text uses
  non-breaking hyphens.~~ *Amended 2026-10-07 (Sprint 19 U3):* the day reads
  the page's language once the field reads as a date ("am oder vor dem
  13.09.2026"); an English ISO date keeps its non-breaking hyphens.
- **Around it.** The price label names the security's currency ("Price (CHF)")
  and the derived-currency line reads "Price in CHF · cash in EUR".
- **Behaviour.** Amount and rate derive each other from whichever was typed; a
  changed quantity or price re-derives the amount from the rate; a changed
  security, depot, date or kind re-prefills a *suggested* rate but never one
  the operator typed. A missing amount on save is named on its own field.

## Amendment 2026-09-24 — Position targets in the plan editor *(Sprint 15 pick F2-A, issue 481)*

Board `ux-design-2026-09-23/02-position-soll-entry`, variant A, as built.

- **One table, one form.** A category with assigned securities carries a
  text-style disclosure control beside its name — the chevron plus
  "Positions (n)" in the accent, no button chrome (`.soll-positions-toggle` on
  `.disclosure-button`, `aria-expanded`/`aria-controls`), with the 2 px accent
  focus outline every control carries (board 07). Its position rows
  follow directly under the category in the same `<table>`, indented one level
  deeper, on `--color-bg-muted`, each with its own target input. One save, one
  live Σ. A category whose positions carry a target opens by default.
- **Closed is hidden, never removed.** Collapsed rows carry `hidden` and keep
  their inputs in the form, so closing a category can never read as clearing
  its targets.
- **The category follows its positions.** Once a position carries a target,
  the category's input is replaced by `output.soll-position-sum`: the sum, in a
  dashed `--color-border-strong` box at the input's width, muted, right-aligned,
  with the line "Sum of the position targets — the category follows it" under
  the name. Shown, not entered (ADR-0030 §2).
- **Empty is not zero.** An empty position input is no target; the copy and
  the save both honour it.
- **Fits at 390 px.** The plan table opts out of the scroller's
  `min-width: max-content` (the Risk tables' fit pattern) and position names
  wrap anywhere, so every input stays on screen.
- **The children Σ is live** *(issue 874, board
  `ux-design-2026-09-24/08-classification-detail`, before/after)*. A parent's
  "children Σ n%" hint (#467, `.hint.target-consistency`, the mismatch colour
  when it disagrees with the parent's own weight, never blocking a save) is
  recomputed on every input, exactly as the Σ footer is, and on load by the
  same computation: each child counts with the weight it steers by, so a child
  that follows its positions counts with their sum. Its form and colour are
  unchanged; it simply no longer vanishes between the first keystroke and the
  save — it is the only place a parent at 65 % over children adding up to 60 %
  shows, because the Σ footer counts the parent alone.
- **An archived version is read-only** *(issue 1187, Sprint 21 γ6; board
  `ux-design-2026-10-09/06-classifications` ④, before/after; ADR-0027 §3 and
  its note of 2026-10-08)*. Picked in "Plan version:", an archived version
  steers nothing and opens read-only:
  - **The version bar** keeps the picker and "Rename", which act on the
    version, not its targets; "Duplicate plan", "Activate this plan" and the
    draft's hint are not rendered for it.
  - **A `note` data note** under the bar (`data-role="soll-archived-note"`,
    in a `role="status"` region) says "Archived — this version steers nothing
    and is read-only; the Wealth page follows the active plan. To change it,
    activate it or duplicate it as a draft." and carries the two remedies
    inside it (H6.1): "Activate" · "Duplicate as draft", `.link-button`s that
    fire the bar's own `activate_soll_plan` and `duplicate_soll_plan`.
  - **The weights are `disabled`,** category and position inputs alike, as
    the cash target already is for any version; "Save plan" and "Copy from
    another view…" are not rendered (a copy-in fills inputs nothing can
    save); "Delete plan" stays, because deleting a version is not a write
    into it.
  - **The context refuses too.** `Targets.writable_plan/1` is the one rule:
    the plan-addressed writes (`edit_plan/5`, `set_targets/5`,
    `delete_target/4`, `delete_position_target/5`) answer
    `{:error, :plan_archived}`, and the API's `plan_id` reads it for its
    "is archived: activate it, or duplicate it into a draft". A form loaded
    while the version was active and saved after another tab archived it
    gets the problem note "Not saved: “Plan 2025” is archived and steers
    nothing. Activate it or duplicate it as a draft, then edit." in the
    page's result slot, the name in `<bdi>`, brought into view and focused as
    every plan refusal is (Plan refusals name their row, issue 945), and the
    editor reloads on that version, read-only.

## Amendment 2026-09-25 — Wealth → Risk: the rule's name as a link, and the rename *(Sprint 16 pick G7-A, issue 872)*

Board `mockups/ux-design-2026-09-24/07-rule-name-affordance`, variant A (the
owner's pick, plan D-5), with Part 1 of the same board for the rename (plan
D-6, ADR-0049 §4 as amended). Built by Sprint 16 Lane D in
`PortfolixirWeb.RiskLive` and `PortfolixirWeb.Risk.PolicyRuleDialog`.

- **The name is the one way into the rule, and it looks like it.** In the
  findings table the rule's name carries the link treatment **at rest**:
  `.link-button`'s accent colour and underline, bold because it heads its row.
  `.policy-rule__name` no longer overrides the colour or the underline, and
  its `:hover` rule is gone; the focus ring and the 44 px under a coarse
  pointer stay. One treatment for "open this rule" across the section: the
  scheduled and retired names below the table already carried it. No kebab
  and no standing "Edit" button (variants B and C): at 390 px the table keeps
  its three columns. Colour and underline are two cues, so the control does
  not rest on colour alone, `forced-colors` included. The coral accent's
  light-mode contrast for body-size link text is the token question every
  `.link-button` already has, not a property of this pick. *(Closed by issue
  908, Sprint 18 pick H5: {colors.accent-coral} is `#ce1b42` in light mode,
  5.44:1 on a panel.)*
- **The dialog names the rule on edit too.** The name field is the first
  field of `.form-grid` on create **and** on edit (`maxlength` 255). The
  heading keeps the stored name until the rename is saved.
- **What saving does is said before it happens.** With only the name changed,
  the hint under the fields reads "Only the name changes: saving creates no
  new version …" in place of the version note, and the primary button reads
  **"Save name"**; the "In force from" date plays no part. With the name and
  any field of the predicate changed, the version note stays and gains a
  second line (`.hint__line`): "The new name applies to the rule with all its
  versions."; the button stays "Save new version", and one save writes both
  or neither. A blank name is the field's own error, as on create.
- **A retired rule** opens the same dialog from the retired list and is
  renamed the same way; a rename there creates no version either.
- **The German button reads "Namen speichern"** (the accusative the verb
  takes), where the board drew „Name speichern“; the build reuses the
  catalogue's existing entry for "Save name" rather than adding a second
  spelling of one action. Recorded by the Sprint 16 S3/S4/D review round
  (LD-5), so the board and the spec agree.
- **The dialog keeps the rule's own subject** among its choices even when
  that security is retired (the remedy ADR-0049 §8 gives), so a rename of
  such a rule stays a rename and never moves it to another security (review
  round, LD-1). A new rule is still not offered a retired security.

## Amendment 2026-09-25 — A refusal that names rules makes each one reachable *(Sprint 16 pick G6-A, issue 871)*

Board `mockups/ux-design-2026-09-24/06-view-rule-reach`, variant A (the
owner's pick, plan D-5). Built by Sprint 16 Lane D in
`PortfolixirWeb.PolicyRuleReferences`, used by `BucketsLive`,
`ClassificationsLive` and the securities delete-blocked dialog.

- **The form stays.** A delete of a view, a category or a classification that
  rules read is refused in the page's existing message band, as Sprint 15's
  board `06-rule-reference-409` fixed; a security keeps its "Cannot delete"
  dialog. No new element. The refusal dialog for view deletes (variant C) is
  declined: it would reopen that pick for one of three kinds of delete, and a
  view has no second way out to offer.
- **Each rule is a link to where it lives.** A rule belongs to the view it
  applies in (its context, ADR-0049 §1), and Risk shows only the active
  view's rules. So each rule reads `“name” (status, view “View”)` —
  `„Name“ (gilt, Ansicht „Alles“)` in German — and **only the name** is the
  link, to `/risk?view=<its context>` (`view=total` for a portfolio-wide
  rule). The parenthesis names the view **before** the click, because the
  link changes the active view on every Wealth tab, as a view chip does. The
  band's second sentence is unchanged.
- **A plain `href`, never `navigate`**: a full navigation, so the view scope
  takes the choice and Risk's header names the view on arrival (UX-DR26).
  Arrival is the page as it is; no jump to the row and no highlight. A retired
  rule is behind the page's "retired rules" disclosure, which the "(retired)"
  in the band points to.
- **Link style**: the band's own colour, underlined at a 2 px offset —
  `.alert-error a` and `.confirm-delete-blocked .modal-body a` share the rule
  `.data-note__body a` carries, so the links survive the band's move into a
  data note unchanged. In running text the links take the inline exception of
  the target-size rule (WCAG 2.5.8), as a data note's remedy link does.
- **The rules arrive as data**, never as a finished sentence: the translated
  templates are split around their placeholders before any stored name is
  put in, so a rule's or a view's name is only ever text.
- **Known limit: the link carries the view, not the portfolio.** A rule's
  context is its portfolio and its view, and Risk shows the first portfolio
  only, so a rule of another portfolio (one created over the API, say) is
  named in the refusal but its link opens Risk without it. The limit is
  Risk's, inherited rather than introduced by this pick; a per-portfolio Risk
  is its own follow-up (recorded by the Sprint 16 S3/S4/D review round, LD-4).

## Amendment 2026-09-25 — The booking drawer's split state *(Sprint 16 pick G12.3-A, E25 S6, G07)*

Board `mockups/ux-design-2026-09-24/12-e25-new-marks`, G12.3 variant A (the
owner's pick, plan D-5), as built in `TransactionManagementLive`.

- **When.** **Edit** on a history row whose type is split opens this state of
  the booking drawer instead of the booking form. A split is a fact about the
  security, booked through **Record split** on it; the ledger refuses every
  change to a split row but its note, on the API and MCP as here.
- **Anatomy.** The same `dialog.detail-pane.booking-drawer`, titled "Edit
  transaction". The sub line says what the drawer does before anything is
  tried: a split is a fact about the security, only the note changes here,
  and the change is journaled. Then a `.form-grid` of four **disabled**
  fields with the words of **Record split**: Type ("Split"), Effective date
  (ISO), Security (name and ticker) and "Ratio (new:old shares)" as "2:1",
  the form the history shows. No depot (the row has none), no quantity or
  price, no settlement block and no costs disclosure: a split carries none of
  them. One `.form-help` line states the limit where the correction is tried
  — the effective date, ratio and security are fixed; a wrong split is
  deleted over the API or MCP and recorded again with **Record split** —
  **without a link** (UX-DR26), because no screen deletes a booking yet; the
  link arrives with a "Delete split" action (Part 13, item 5 of the design
  pass). The **Notes** textarea stands open under it, and the foot carries
  **Save note** (primary) and **Cancel** (ghost).
- **Behaviour.** Saving sends the note only and closes the drawer with
  ~~"Note saved"~~ "Booking note saved"; a refused write keeps the drawer
  open with the page's error band. *Amended 2026-10-07 (the PR γ closing
  act, design critic's judgement (c)):* since the page's result is an
  inline result (issue 1064), a note carries its word, and the English
  result read "Note Note saved"; the message now names what was saved.
  German keeps "Notiz gespeichert" after "Hinweis".

## Amendment 2026-09-26 — Accounts & depots: lifecycle controls *(Sprint 16 pick G1-A, issue 328, ADR-0050 §4, §11, §12; board 13 pick G13.1-A)*

Board `mockups/ux-design-2026-09-24/01-accounts-lifecycle`, variant A (the
owner's pick, plan D-5), and board `13-l5a-merged-from`, variant A (drawn in
the batch; silence adopts it). Built by Sprint 16 Lane L5a in
`PortfolixirWeb.PortfolioAccountsLive` and
`PortfolixirWeb.PortfolioAccounts.RenameDialog`.

- **Every entity row carries its own kebab** — the depot row, the cash row
  of a pair and a lone cash account; the repeated row of a shared account
  carries none. Each is named for its row through the shared
  `AppShell.row_kebab` (issue 870): "Actions for Tagesgeld (alt)". A split
  pair's depot row keeps its kebab.
- **The menu is ordered by consequence:** Rename (the edit glyph) · Tag
  separately (the depot row of a pair tagged together only) · Merge into…
  (the new `:merge` glyph, two lines joining into one arrow — no existing
  glyph carried the meaning, UX-DR16) · Delete, last, in
  `.row-context-menu__item--danger`. Merge into… is not danger-coloured: it
  opens a preview, and only the preview's confirm writes.
- **Under 720 px the menu is the existing bottom sheet and names its row**:
  `AppShell.row_menu` takes an optional `caption_name` / `caption_kind` and
  renders `.row-context-menu__caption` ("**Tagesgeld (alt)** · Cash
  account"), shown under 720 px only, where the sheet no longer hangs at its
  row. **In the card** (under 640 px; since Sprint 21's N15 = A wherever
  the table's wrapper is narrower than 840 px) each band's rows become a
  two-column grid, so every
  kebab sits at the end of its own name line; the hover tint covers the
  whole line.
- **Two sub-lines under the name**, both `.account-sub` at 12 px as their own
  lines (`.account-sub--merged`, `.account-sub--former`), readable without a
  click: "merged from <source> · <date>" (the newest merge, then "+N"), and
  "former: <newest former name>" (then "+N"). A merged source's name is said
  once, on the first line; its own earlier names stay in the second, because
  they were renames. The date of the newest merge is a link
  (`.merge-date-link`, the accent, underlined at rest) to that merge's
  entry in the merge records at the end of the page:
  `/portfolios?merge=<record id>#merge-records`, which opens the section and
  that entry's result server-side (Sprint 17 V1, G2-A below).
- **Rename** opens a native `<dialog class="modal rename-dialog">` titled
  "Rename — <name>": one field (only the name is editable; currency and
  portfolio freeze once referenced, §11; role, balance and buckets stay in
  the row), then a `.hint` that states the rename rule's case before
  anything is written — "The current name “X” stays a former name: an import
  that still names it keeps booking to this account (depot)", or, while
  another account of the kind carries X live, "…so the current name is not
  kept: an import that names it books to that account. Merge or rename that
  account to change this." A name another account answers to is refused
  **at the field** (`.field-error`, `aria-invalid`), naming the holder and
  the way out — a former name names the account it belongs to and says to
  remove it there; a live name says "Choose another name, or merge or rename
  that account" (board 14 ⑤); nothing is written. Saving closes the dialog; the row
  changing in place is the confirmation — no banner.
- **Former names** are the dialog's open `.perf-table-disclosure` "Former
  names" with a bordered `.former-names` list: each name, a muted
  `.former-names__origin` line ("merged on <date>") when it arrived by a
  merge, and a ghost **Remove** whose native confirmation says what it costs:
  "Remove “X” as a former name? An import that still names 'X' will then
  create a new account." (a new depot for a depot). Removing acts at once;
  the dialog stays open and a typed name stays typed. No list, no
  disclosure, when there are no former names.
- **Delete asks only when it can succeed.** The page reads what references
  the account as the menu opens. Referenced: Delete opens "Cannot delete"
  directly (the securities page's `.confirm-delete-blocked` dialog) —
  "“X” still has 151 bookings and 1 linked depot (Depot 2) — merge it
  first.", a muted line saying what a merge moves, and **Merge into…** as
  the primary way out, which opens the merge's step 1 for that account.
  Free: one native confirmation naming the account ("…has no bookings and
  no linked depot."), plus "Its bucket assignments are removed with it."
  when it carries any; the row disappearing is the confirmation.

## Amendment 2026-09-26 — Lifecycle merge — preview and confirm *(Sprint 16 pick G2-B, issue 328, ADR-0050 §7, §8, §10)*

Board `mockups/ux-design-2026-09-24/02-merge-preview`, variant B (the
owner's pick, plan D-5), with the three lines board `13-l5a-merged-from`
adds. Built by Sprint 16 Lane L5a in
`PortfolixirWeb.PortfolioAccounts.MergeDialog` (the state) and
`PortfolixirWeb.PortfolioAccounts.MergePreview` (step 2).

- **Placement.** Opened from a row's "Merge into…" or from "Cannot delete".
  One native `<dialog class="modal merge-dialog">` in two steps; the head
  names the source ("Merge Tagesgeld (alt)") with the step under it
  (`.modal-head__step`, "Step 1 of 2 · Target"). The body scrolls; the foot
  is a fixed band (`.modal-footer.modal-footer--band`, the one class board 02
  adds: a top rule, the elevated background, the body's padding). Under
  720 px the same dialog is a bottom sheet in the booking drawer's shape
  (full width, at most 88 % high); its foot stacks — the reason a confirm
  waits (`.merge-footer__why`, with "↓ "), the confirm on a line of its own,
  then Back or Cancel — so no account name breaks inside a button.
- **Step 1 — the target.** `.merge-route` names the source with its currency,
  role, buckets, bookings and balance (a depot: buckets and bookings). Every
  other account of the kind is a `.merge-target` radio row (44 px minimum)
  with its name, a muted meta line and its balance. The legal ones come
  first under "Target — receives every booking"; the rest follow under the
  `.merge-sub-caps` "Not selectable (N)", disabled on `--color-bg-muted`,
  each naming every reason as text ("different currency, different
  buckets"). The only legal target is chosen; the chosen row takes UX-DR16
  class 3 (tint plus a 3 px leading edge). A basis line states the rule
  ("Selectable: same currency, same liquidity role, same buckets." — "same
  default buckets" for a depot). With no legal target the step says "No
  account meets the conditions." and the foot offers only Close. An account
  whose name another account of its kind carries — the twins a merge exists
  for — is named, on the source line and on its target row, the way the
  import preview's options name it (F1 below): "Verrechnungskonto · at
  Depot 1", a depot "Sparplan · with Giro" (the closing act, #328).
- **Step 2 — the preview of exactly that pair, cash.** `.merge-route`
  "Source → Target" with the target's currency and role; the balances as a
  sum in `.merge-identity` (source + target = target after, the result
  marked by the accent edge) with the balance if the equal bookings are
  removed under it; a basis line (as of today, computed from the bookings,
  checked before saving); `.merge-counts` (bookings that move, transfers
  dropped, set balances adjusted and dropped, equal bookings, and — board 13
  — the linked depots that move); the restated set balances as a table
  (Date · Account · Set · + other account · After), each only where the
  merge changes it; the equal bookings as `fieldset.merge-choice` with its
  table and two `.merge-option` radios, **neither checked**, each stating
  the balance it leads to — "remove as duplicates" also naming, in a muted
  line, what it changes outside the two accounts (board 13); then a note
  (the former names the target gains) and an attention note (the source is
  deleted; cannot be undone; journaled). The figures that depend on the
  choice follow it, and read "keep both" until one is made.
- **Under 720 px the two tables become two-line rows** (`.merge-lines`):
  "date · account" over "set + other = **after**", and "date · kind" over
  the amount and where it stands. Exactly one of the two forms is displayed
  (`.merge-wide` / `.merge-narrow`).
- **The depot variant** has no balances: its route names the target's
  buckets, its counts the bookings that move, the security transfers
  dropped and the equal bookings; "Affected positions" is a table with, per
  position the source holds, the quantity as "source + target →" over the
  after figure, and the average cost and the realized result as
  "source · target →" over theirs ("—" where the target holds none); a basis
  line; and — board 13 — one line per split whose combined rounding differs
  from the two rounded apart, with its date and ratio. Its note adds that
  the target keeps its cash account.
  - **The realized column is named for its moving average** *(security
    review 2026-10-12, K11; board `mockups/ux-design-2026-10-27/04-merge-restatement`
    ②, before/after)*: the column head and the phone line's label read
    "Realized (moving avg.)" / "Realisiert (gleit. Ø)", never "Realized
    gain/loss", and the basis line names it — "the depot's result by moving
    average over both depots' buys" — and ends with one sentence: "Realized
    gains by FIFO (Cash flow → Trades, a security's Trades tab) do not
    change unless equal bookings are removed as duplicates, which takes them
    out of the queue: the FIFO queue belongs to the security, not the
    depot." / "Die realisierten Gewinne nach FIFO (Cashflow → Trades, der
    Trades-Tab eines Wertpapiers) ändern sich nicht, außer gleiche Buchungen
    werden als Duplikate entfernt, was sie aus der Reihe nimmt: Die
    FIFO-Reihe gehört dem Wertpapier, nicht dem Depot." Two figures called "realized" never stand side by side
    unnamed.
- **The confirm** is `.button-danger` "Merge into <target>" at the band's
  end. While the equal bookings' choice is missing it is disabled —
  `.button-danger:disabled` at 45 % opacity with the not-allowed cursor,
  never merely pale: its reason stands beside it as text ("Choice for 2
  equal bookings missing"). Confirming applies the plan the preview's digest
  covers, closes the dialog and reports the result inline above the table
  (`AppShell.inline_result`, a note: "Merged X into Y: 3 bookings moved, 3
  removed."), until the next action or its dismiss.
- **A changed plan** re-renders step 2 with the fresh preview under an
  attention note — "The accounts changed while the preview was open.
  Nothing was merged; the preview now shows the new state." — and a line
  naming what changed ("balance of Tagesgeld 8,400.00 → 8,450.00 EUR").
  **A choice made before does not survive** (decided here, design pass
  Part 2's open point): a changed plan is a new question, so the confirm
  waits again.
- **A refusal the preview finds** (a position whose buckets differ between
  two depots, say) is a problem note in step 2 — the reason in the
  operator's words, each refused position with both bucket sets, the remedy,
  and **Check again** — and the foot offers Back and Close, never a confirm.
  A refusal that means particular bookings names each on a
  `.merge-refusal__position` line, the account bold, the date and the number
  last (board 14, L3–L5 review round): "Set balance of **Tagesgeld (alt)** on
  2025-06-30 · no. 4711" for a set balance that still carries an import hash
  or whose adjusted amount the amount column cannot hold, and "Buy (Sell)
  without an amount in **<account>** on <date> · no. <id>" for the booking
  that makes it so, whose remedy is to record that booking's amount.
- **Live regions:** one `role="status"` region for the changed-plan note and
  one `role="alert"` region for a refusal of the confirm just pressed, both
  present before any note (UX-DR17: politeness per region, never per note).
- **A link to a merged-away security** lands on the survivor with board 03's
  note at the top of its detail ("The link led to a security that was merged
  into this one on <date>."), and a benchmark naming one redirects the
  Wealth page to the survivor with the same note under the performance head
  (board 13); both dismissible, both gone with the next navigation, both
  shown only when the merge records say so.
- **Dialog count:** the lifecycle adds three native dialogs (rename, merge,
  and Accounts & depots' "Cannot delete"), all on the `ModalDialog` hook,
  none with `aria-modal`. The Overlays bullet's record of nine (2026-09-15)
  now reads fifteen `<dialog>` elements in `lib/portfolixir_web/`, still
  with zero `aria-modal`.

## Amendment 2026-09-26 — Security merge — target, identity, preview *(Sprint 16 pick G3-A, issue 608, ADR-0050 §8, §9, §10, §12)*

Board `mockups/ux-design-2026-09-24/03-security-merge`, variant A (the
owner's pick, plan D-5). Built by Sprint 16 Lane L5b in
`PortfolixirWeb.Securities.MergeDialog` (the state and step 1) and
`PortfolixirWeb.Securities.MergePreview` (step 2). The flow is G2-B's
anatomy — the same `<dialog class="modal merge-dialog">`, band foot, bottom
sheet under 720 px, live regions and changed-plan rule — and this amendment
records only what the security adds.

- **Entry.** The row menu's "Merge into…" (the `:merge` glyph) sits after
  "Mark as benchmark" and before Delete, not danger-coloured. "Cannot
  delete" offers it too, as a ghost button under a muted line saying what a
  merge moves, where bookings or quotes are what block the delete; where a
  policy rule or a research entry blocks it, a merge would be refused as
  well, and the dialog stays as it was.
- **Step 1 — the target is searched, not listed.** The securities list is
  too long for G2's radio list, so `.merge-route` names the source (ISIN,
  currency, bookings, created date) above a `.search-field` ("Name, ISIN,
  WKN or ticker", at most 100 characters); the matches (at most 25, the
  source left out) are G2's `.merge-target` rows, each with its bookings
  count and a meta line (ISIN · currency · asset class, plus "Benchmark" or
  "Retired"). The legal ones come first under "Target — receives bookings,
  quotes and settings"; the rest under "Not selectable (N)", disabled, each
  naming its reasons as text ("different currency", "only one of the two is
  a benchmark", "retired", "other quote basis"). A single legal match is
  chosen; nothing else is. The basis line states the rule: "Selectable: the
  same currency, both or neither a benchmark, the target not retired; with
  quotes also the same “treat synced quotes as raw”. The preview checks
  everything else."
- **Step 2 — two cards, because the names can be equal.** `.merge-pair`
  sets the source and the target side by side (a 1fr · arrow · 1fr grid,
  stacked with a ↓ under 720 px), each card a role line in 10.5 px caps —
  "Source · deleted" in `--color-danger` (`.merge-pair__role--gone`),
  "Target · stays" muted — then the name, the ISIN in mono, and "N bookings ·
  created <date>". Nothing else tells two equal names apart.
- **The ISIN choice (G3-A)** is `fieldset.merge-choice` "ISIN afterwards"
  with two `.merge-option` cards, **neither checked**: "Keep <target ISIN>"
  tagged "the target's ISIN" ("<source ISIN> becomes a former ISIN of this
  security."), and "Adopt <source ISIN>" tagged "the source's ISIN"
  ("<target ISIN> becomes a former ISIN; the target carries <source ISIN>
  afterwards."). The tag is `.merge-option__tag` (11 px, muted, after the
  title). Only when Adopt is chosen does `.merge-option-field` follow that
  card — "ISIN change on", an ISO date field in mono, today by default,
  with its `.field-error` at the field. The fieldset is absent when the
  engine says no choice is required (the two share an ISIN, or one has
  none).
- **Everything that follows the choice is one form** (board 03, why A): the
  holdings as G2's `.merge-identity` sum in shares — "Source + Target =
  Holdings afterwards" (the sides carry their own gettext context, "merge
  side", because a bare "Target" is the allocation column's "Soll") — with
  the figure if the equal bookings go under it; a basis line (every depot,
  as of today, from the bookings; the sum holds per depot on every day and
  is checked before saving); `.merge-counts` (bookings that move, equal
  bookings "— choice below", days with quotes in both "— the target's
  applies" and how many of them manual, the source's settings that move and
  are dropped, the events that move); the equal bookings as G2's
  `fieldset.merge-choice`, its table cut to three rows with "Show the other
  N pairs" (`.merge-more`) and the two unpreselected options.
- **The FIFO restatement, under the holdings** *(security review
  2026-10-12, K11; board `mockups/ux-design-2026-10-27/04-merge-restatement`
  ①, pick Q4 A)*: the merge pools the two securities' FIFO queues, so a sale
  can close the other's older lot — the merge's one money consequence that
  the holdings sum does not conserve. Between the holdings' basis line and
  `.merge-counts` stands `div.merge-fifo` (`data-role="merge-fifo"`), open,
  in the depot preview's anatomy and nothing new: a `.merge-block-head`
  "Realized gains (FIFO)" / "Realisierte Gewinne (FIFO)"; a `.merge-wide`
  `table.merge-positions` with "Close year · Source · Target → afterwards ·
  Change" (one row per close year, "source · target →" small over the bold
  after figure, "—" where a side closes no trade that year, the change
  signed or a muted "unchanged" / "unverändert"), then the row "Open
  positions (cost)" / "Offene Positionen (Einstand)" as "source + target →"
  over its after figure, set off by a `--color-border-strong` top rule
  (`tr.merge-fifo__open`); under 720 px the same rows as `.merge-lines`
  ("Realized 2026" / "Realisiert 2026" over "source · target → **after**"
  and "Change +46.40" / "Änderung +46,40" small); and a `.merge-basis`
  line: in the security's currency, before each security over its own
  queue, afterwards over the merged one, realized and open cost moving by
  the same amount unless a sale no lot covered before is covered afterwards,
  the proceeds staying. The change column is tabular
  (`td.merge-fifo__change`). A row in another currency than the security's
  names it after its label. **Unchanged state:** where no realized amount
  and no open cost moves the block is one `.merge-basis` line, "Realized
  gains (FIFO): no realized amount and no open cost moves; which lot a sale
  closes, and with it holding periods and annualized returns, may." /
  "Realisierte Gewinne (FIFO): Kein realisierter Betrag und kein offener
  Einstand ändert sich; welchen Posten ein Verkauf schließt, und mit ihm
  Haltedauern und annualisierte Renditen, kann sich ändern.", in place of
  the head and the table. It says what it compares — sums — and not that
  nothing moves: the source's lot can stand open in the target's place. The figures follow the equal bookings' choice, as the holdings
  do. "Open positions" is the Trades tab's own term ("Open positions
  (FIFO)" / "Offene Positionen (FIFO)"), reused with "(cost)" rather than
  the board's new "Offene Posten" (board 04, found while drawing 2).
  *Amended 2026-10-31 (#1198, the amendment's D-5; board
  `ux-design-2026-10-09` 09, the addendum to ① N8):* where a side has a
  pooled sale that is not convertible (`unavailable_trades`, in no sum
  above), one more `.merge-basis` line (`data-role="merge-fifo-unavailable"`)
  closes the block, in either state, in the realized facet's words with the
  count per side: "Afterwards 1 sale is not convertible — a buy it closes
  has no figure in the sale's currency — and is in no sum above; before,
  source 0 · target 0." / "Danach ist 1 Verkauf ohne Umrechnung — ein Kauf,
  den er schließt, hat keinen Gegenwert in der Währung des Verkaufs — und in
  keiner Summe oben; vorher Quelle 0 · Ziel 0." A change the table shows is
  so never a trade that left every sum unnamed.
- **Four tables, each only when it has rows** (`.merge-table`, a cell's
  reason muted under its value): the colliding **manual** quotes ("Date ·
  Target · applies · Source · dropped", the source's struck through in
  `.merge-table__drop`; the synced collisions are only counted, the rest go
  to the manifest); the source's settings in active, draft and archived
  plans (category per tree, position targets, position buckets), each with
  "moves" or "is dropped" and why; the events that stand the same in the
  target ("both stay", with where a duplicate is deleted afterwards); and
  the master data that differ ("Field · Source · Target · Afterwards", with
  "adopted: the target had none." where the target takes a value). Then a
  note (an import that names the source books to the target) and the
  deletion warning.
- **The confirm** is "Merge into <target>" (`.button-danger`), disabled with
  its reasons beside it while the ISIN or the duplicates' choice is missing
  ("Choice for the ISIN missing · Choice for the equal booking missing"). It
  applies `plan_digest` with both choices and `isin_changed_on` (sent only
  for Adopt), closes the dialog, opens the survivor's detail and reports the
  result inline (`AppShell.inline_result`, a note: "Merged X into Y: …"),
  kept through that one navigation. A write the database refuses (an ISIN
  whose check digit is wrong, say) is a problem in the `role="alert"` region
  quoting the refused field; nothing is merged.
- **A refusal** is one problem note that names **every** failed guard: the
  first as "Merging is not possible: …", the rest as "Also: …" — the
  currency pair, the research entries with their count and newest date, the
  policy rules as a list of links (`.merge-refusal__rules`, each rule by name
  with its state and view, G6-A's reference) plus "A rule that has been in
  force keeps its subject as part of its history.", a split one side lacks
  with its date, ratio and the side's earlier booking or quote, a split that
  would restate a depot it did not restate before. A reason names
  identities by kind and count ("2 identifiers of the two would no longer
  lead to the target:", "the source's ISIN fails its check digit"); their
  values follow as data lines (board 04 ③, H11): one
  `.merge-refusal__position` line each, its kind as a muted
  `.merge-refusal__kind` label ("ISIN of the source (as imported):", "Name
  of the target:"), the value in `<bdi>`, an identifier in the pair cards'
  mono face, a name in the text face with its currency after it. Where the
  reverse merge passes, the remedy says so ("merge the other way — the
  target into this security") and **Merge the other way** opens that pair's
  preview; where it
  is refused too, "The other way is refused too: …" and "No direction is
  possible; both securities stay unchanged.", with no remedy the version
  does not have. A split mismatch offers **Check again** after its remedy;
  two ratios on one day say to delete the split with the wrong ratio in the
  Transactions tab (board 03, board 14 ④), and that remedy speaks alone. A
  source split that still carries an import hash is named "Split on <date>
  · no. <id>" with its remedy (change its kind back, or delete it) and
  **Check again** (board 14 ③).
  The foot offers Back and Close, never a confirm.
- **The survivor names its history** on its detail overview's basis line,
  after the asset class: "former ISIN <ISIN> (until <date>)" and "merged on
  <date> from “<name>” (then <ISIN>)" — one clause per merge record, readable
  without a click. The clause's date links that merge's entry in the merge
  records on Accounts & depots, as the account sub-line's does (Sprint 17
  V1, G2-A ⑤).
- **Dialog count:** one more native dialog; the lifecycle's record above now
  reads sixteen `<dialog>` elements in `lib/portfolixir_web/`, still with
  zero `aria-modal`.

## Amendment 2026-09-26 — Import preview after ADR-0050 — what each row will do *(Sprint 16 picks G4-A and G4b-A, issue 884, ADR-0050 §2–§5)*

Board `mockups/ux-design-2026-09-24/04-import-memory`, variant A (the
owner's pick, plan D-5), and board `04b-import-memory-ambiguity` (drawn in
the batch before the code: F1 as a before/after, G4b variant A recommended
and built, open to a comment naming B or C). Built by Sprint 16 Lane L5b in
`PortfolixirWeb.ImportsLive`.

- **A mapping row reads left to right as source, count, choice.** Each cash
  and depot row of the mapping step is a `.mapping-row` (grid, aligned to
  the top): the file's name, then `.mapping-count` — "N already imported ·
  K internal transfers dropped · **M new**", or "**nothing to create**" when
  none of the row's bookings is new — then `.mapping-target`, the select with
  its notes under it. Each segment shows only when its count is above zero;
  board 04 draws the transfer segment ("2 interne Umbuchungen entfallen"),
  added by the L3–L5 review round (F2). The count is the apply's own run
  under the prefill, rolled back: "already imported" is every layer that
  skips a booking (content hash, a merge's retired hash, an equal booking by
  its economics), so a file saved again after a merge reads "nothing to
  create". *Amended 2026-10-31 (issue 1180; board
  ux-design-2026-10-09/07-imports ②, pick N20 A):* **a changed row is
  recounted under the chosen mapping.** A change of what the apply books
  under (an account, a depot's cash account, a security) runs the dry run
  again under the operator's mapping, one run at a time; its answer is what
  the confirm skips and books, so "+ Neu anlegen" renamed onto the account it
  came from reads "12 Buchungen bereits importiert · **1 neu**", and the lead
  note and the cards follow from the same answer. While it runs, the row
  whose choice the shown count does not answer dims at once (`.stale-value`,
  `aria-busy="true"` on the count); after half a second without an answer
  (the seconds-class rule: a small file's recount never flickers a cue) the
  recomputing cue stands under it: basis "counted before the choice", word
  "recomputing" — "counted before the choice · recomputing" / „vor der Wahl
  gezählt · wird neu berechnet". A recount releases no withheld name (the
  release is judged on the name's own resolution), and a row the operator
  changed keeps its select even when its recount finds nothing new. Under
  720 px a row is one column (source, count, choice, notes; a depot's cash
  select last).
- **Notes under the select say only what is not obvious** (`.mapping-basis`,
  12 px muted): "matched by a former name — <account>, formerly “<name>”"
  when a former name did the prefill; "no account under this name; it is
  created only with its first new booking" when "+ Create new" has nothing
  new to create (since 2026-10-08 only where such a row still shows its
  select, see below). A file with nothing new at all says once, at the head
  of the preview, how many entries are already imported and how many
  internal transfers are dropped, then: "The import creates nothing: no
  booking, no account, no depot, no security."
- **A re-drop with nothing new leads with that note and asks for no mapping
  it does not need** *(2026-10-08; issue 1168, Sprint 20 PR α A5; board
  `mockups/ux-design-2026-10-07/01-import-preview` ②, before/after)*.
  - **The note leads.** The nothing-to-import `note` data note
    (`data-role="nothing-to-import"`) stands under the format line and
    before the cards, outside the apply form, said once; nothing repeats it
    above the confirm. It shows when no booking of the file is new and the
    import recognises something (a hit on any layer, or a dropped transfer).
    *Amended 2026-10-31 (issue 1207 (1); board
    `mockups/ux-design-2026-10-09/07-imports` ⑦):* **when the correction
    section shows, the note says so last**, so "creates nothing" does not
    read as "nothing to do": "%{count} bookings already imported differ from
    the file, though: correct them under “Already imported, with a different
    amount” below." / „3 bereits importierte Buchungen weichen aber von der
    Datei ab: unten unter „Bereits importiert, mit anderem Betrag“
    korrigieren." (a real plural; one booking: "…differs …: correct it…"),
    the quoted heading a link to `#import-correction`. When every listed
    line is one the confirm leaves, the ending is "…: see why under “…”
    below." / „…: unten unter „…“ steht, warum." The note stays a `note`;
    no CSS.
  - **A mapping row with no new booking shows no select**, in any file, the
    rule being per row. Its count keeps "N bookings already imported ·
    **nothing to create**"; in the select's place `.mapping-target` holds one
    `.mapping-basis` line (`data-role="mapping-nothing-new"`), the #923
    security row's anatomy: "No mapping needed: the import books nothing
    under this name." / "Keine Zuordnung nötig: Der Import bucht unter diesem
    Namen nichts." The notes under a select (a former-name match, "+ Create
    new" creating nothing, the remember box) give way with it. A depot row
    loses its cash select too, and above 720 px takes the cash rows' two
    columns (`.mapping-row.depot:has(> .mapping-target:last-child)`, under
    `min-width: 721px` so it cannot override the 720 px one-column block).
  - **Two rows keep their selects whatever their count:** a name the stored
    history never saw (its note and its choice stay, as above: it is counted
    missing until chosen), and a cash row that a depot row still showing its
    selects names as its cash account (`"pp:<name>"`), because that depot's
    link reads it. The exception follows the depot's current choice: once
    the depot settles against an existing account instead, the cash row
    shows the line.
  - **What Apply sends is unchanged.** A row with no select carries its
    choice as hidden inputs under the select's names — `cash[<key>]`,
    `depot[<key>][target]`, `depot[<key>][cash]` — so the mapping, the
    still-to-map hint and the apply's parameters read what they read before.
    One case could not be confirmed before and can now: a depot row with no
    new booking whose file names no cash account for it (a depot that only
    ever received deliveries) is not asked for one and is passed to the apply
    as an undecided row with nothing new, which resolves the name itself and
    holds it (ADR-0050 §3, §4). "Confirm import" stays enabled; it writes
    nothing and reports every duplicate with its layer.
  - **No bucket tag on a file that creates nothing** (board 01, found while
    drawing 3). When no booking of the file is new, no account is created,
    so the "Bucket tag for new accounts" panel is not shown; the absent
    field leaves the mapping's value as it was, and the apply tags nothing.
- **The bucket tag starts empty** *(2026-10-08; issue 1174, Sprint 20 PR α
  A5; board `mockups/ux-design-2026-10-07/01-import-preview` ⑦ and its
  found-while-drawing item 5)*. The panel `#import-bucket-tag` ("Bucket tag
  for new accounts" / "Bucket-Tag für neue Konten") offers the tag rather
  than promising it: the sentence over the field reads "Optional: a bucket
  tag for the accounts this import creates." / "Optional: ein Bucket-Tag für
  die Konten, die dieser Import anlegt."; the field starts empty and shows
  its placeholder, "e.g. PP Import" / "z. B. PP Import"; the closing line
  about reusing a bucket and the tags of mapped accounts is unchanged. The
  "No tag — leave the new accounts untagged" checkbox is gone: the empty
  field is no tag, as it always was. An import therefore creates no bucket
  unless the operator names one, and never labels a converted bank file a
  Portfolio Performance import. What Apply sends is unchanged: an empty or
  blank field reaches the apply as no tag.
- **The counts by kind add up to "Entries"** *(2026-10-08; board
  `mockups/ux-design-2026-10-07/01-import-preview`, found while drawing 2)*.
  A refund a row splits off counts under its own kind
  (`Preview.counts_by_kind/1` reads the companions), as the "Entries" card
  always counted it: a file whose dividend splits off a refund reads
  "Einträge 3" over "Einlage 1 · Dividende 1 · Steuererstattung 1".
- **A fresh instance's portfolio record is named** *(2026-10-08; issue 1173,
  Sprint 20 PR α A5; board `mockups/ux-design-2026-10-07/01-import-preview`
  ⑥)*. The page passes no portfolio; on an instance with none, the apply
  creates the internal default one (`Portfolios.default_portfolio/1`,
  ADR-0024) and binds everything to it. Only then, a second muted line
  stands under the format line (`<p class="muted"
  data-role="import-portfolio">`, no CSS of its own): "No portfolio record
  yet: the import creates “Default” (EUR) and books into it." / "Noch kein
  Portfoliodatensatz: Der Import legt „Default“ (EUR) an und bucht darin."
  "Portfolio record" / "Portfoliodatensatz" is the word of the admin list
  "Portfolio records (compatibility)" under Accounts & depots, where the
  record shows again. The name and the currency are placeholders filled from
  what `default_portfolio/1` creates (`Portfolios.default_portfolio_attrs/0`):
  stored data, like a bucket name, and not translated. With a record there
  is nothing to say (UX-DR2), and the line is absent. The companion's
  `first_setup` prompt says the same: accounts and imports bind to the
  earliest record, which the first import or account creates as "Default"
  (EUR). *Amended 2026-10-31 (issue 1178; board
  `mockups/ux-design-2026-10-09/07-imports` ⑨):* **the done page names the
  record the import created**, in the preview's words: a muted line right
  under the counts (`<p class="muted" data-role="import-portfolio">`, no CSS
  of its own), "The import created the portfolio record “Default” (EUR) and
  booked into it." / "Der Import hat den Portfoliodatensatz „Default“ (EUR)
  angelegt und darin gebucht.", read from the apply's result
  (`created_portfolio`), the name and the currency set in `<bdi>`. An import
  that found a record says nothing.
- **A row none of whose bookings is new needs no decision** — the account
  rows' rule (board 04, note 4: an ambiguous cash or depot name with nothing
  new is left undecided and blocks nothing), and since 2026-10-06 the
  security rows' too *(issue 923, Sprint 19 PR β B4; board
  `mockups/ux-design-2026-10-04/09-import-correction` ③, before/after)*.
  When every booking of a security the preview asks a decision for (an
  ambiguous or vetoed match, identifiers pointing at different securities,
  or a creation that would strand configuration) is one the apply skips
  before it resolves a security — already imported by its content hash, a
  merge's retired hash or an earlier row of the same file under the same
  security, or an unimportable line such as a zero amount — the row takes
  the account rows' anatomy: `.mapping-count` under the file's name with the
  account rows' own strings ("6 Buchungen bereits importiert · **nichts
  anzulegen**"), then `.mapping-target` with the select and one
  `.mapping-basis` line: "Keine Entscheidung nötig: Der Import bucht für
  dieses Wertpapier nichts. Ein hier erfasster ISIN-Wechsel wird trotzdem
  wirksam." The decision paragraph, the candidate list and the
  configuration acknowledgment give way. The select stays, with its
  ISIN-change box when the chosen security offers one, because a recorded
  ISIN change still runs at the start of the apply (ADR-0050 §3); left as it
  is, the row passes nothing to the apply. It no longer disables Confirm, is
  not named in the still-to-map hint, and the plain creations' summary
  ("N neue Wertpapiere werden angelegt") does not count such a security
  either. Only those layers count here — an equal booking found by its
  economics, or an internal transfer, is judged on resolved ids after the
  decision, and a layer added later fails closed — so a security with one
  new booking keeps its decision. A key-collision row keeps its text and its
  block whatever its bookings: the apply refuses that file (no CSS of its
  own; the rules of `.mapping-row` apply). *The basis line deviates from
  board 09*, which reads "Eine gewählte Zuordnung, etwa ein ISIN-Wechsel,
  wird trotzdem ausgeführt.": on such a row a remap books nothing and
  "+ Neu anlegen" creates nothing, so the line promises only what still
  takes effect, a recorded ISIN change (the #923 review round).
- **"Remember this mapping" (G4-A)** is `.mapping-remember`, a checkbox in
  the row, **ticked by default**, shown only where the operator changed a
  prefill onto a differently named account and remembering is possible. Its
  line (12 px muted, indented under the label, the box's
  `aria-describedby`) says what happens: "“<name>” becomes a former name of
  <account>; once a booking under the name has been imported, a future
  import maps the name by itself." *(amended 2026-10-08, the α closing act's
  EC-F2: a name no booking was imported under is asked again until one
  is)*, or, where the name
  is another account's former name, "…and is then no longer a former name of
  <other>." (the move ADR-0050 §4 added). Unticked: "Holds for this import
  only. A future import suggests “<prefill>” again." Where the name is
  another account's live name, no box: a muted line says the choice holds
  for this import only and links Accounts & depots, where a merge or a
  rename changes it. The box posts through the existing
  `remember[<group>][<opaque row key>]` path.
- **Same-named accounts are told apart in the options (F1).** An option
  whose name another option of the same list carries adds, after a middle
  dot, what differs: a cash account its linked depots ("at Depot 1", "no
  depot"), else its currency, else "created <date>"; a depot its cash
  account ("with Giro"), else its created date; "no. <id>" only when nothing
  else differs. Unique names are unchanged. An ambiguous row gets no prefill
  ("Decide…") and an attention note naming the candidates by the same labels,
  saying the choice holds for this import and cannot be remembered while
  more than one account carries the name, with the Accounts & depots link.
- **A name the stored history never saw gets no prefill** *(2026-10-08;
  issue 904, Sprint 20 PR α A3; board
  `mockups/ux-design-2026-10-07/01-import-preview` ①, pick L1 = A; ADR-0050
  §2 as amended on 2026-10-07)*. **The signal:** a file cash-account or
  depot name none of whose rows has a content hash held by a live
  transaction or a retired hash, while another name of the same file, in
  the same portfolio, has such a row (`Imports.reimport_counts/2`'s
  `unseen_names`) — typically an account or a depot renamed in Portfolio
  Performance, whose rows all miss because names are hash inputs. A repeat
  inside the file and an equal booking found by its economics do not count;
  names compare exactly. **The row:** no prefill, whatever resolution would
  give — "+ Create new", or the account a live or a former name of another
  account leads to — so the select stays on its empty state, "Decide…" /
  "Entscheiden…" (the ambiguous row's msgid). Under the select, in the place
  the ambiguous note takes, ONE `attention` data note
  (`data-role="mapping-unseen-name"`): "No booking under this name has been
  imported yet, though the file's other names have. If the account was
  renamed in Portfolio Performance, choose the existing account here;
  otherwise “+ Create new”." / "Unter diesem Namen ist noch keine Buchung
  importiert, unter den anderen Namen dieser Datei schon. Wurde das Konto in
  Portfolio Performance umbenannt, hier das bestehende Konto wählen, sonst
  „+ Neu anlegen“."; a depot row says "depot" / "Depot" in both places.
  **Counted missing**, even when none of its bookings is new (unlike an
  ambiguous row, whose hash hits resolve nothing — here there are none): the
  row is named in the still-to-map hint
  (`#import-missing-hint`, "cash account: <name>" / "target depot: <name>"),
  which describes the disabled confirm (`aria-describedby`); the confirm
  unlocks once a choice is made. **The note stays after a choice**, so the
  row does not reflow; a choice of a differently named account shows the
  "remember" box, ticked (G4-A), and no "matched by a former name" line, as
  the row was not matched. An ambiguous row that is also unknown carries
  both notes, this one first. **Unaffected:** a first import, a file in
  which no name has a hit, and a file whose every name has one are
  prefilled as before. **Under 560 px** this note and the ambiguous note
  (board 01's found-while-drawing item 8) join the correction note's
  selector list: the body wraps under the glyph and the word and takes the
  note's full width; neither has a rule of its own. *Amended 2026-10-09
  (issue 1195; ADR-0050's amendment of 2026-10-09, "the probe reads the dry
  run"; board ux-design-2026-10-09/07-imports ④):* **withheld until the
  dry run answers.** The first pass (hash layers alone) names the row; while
  the background dry run runs, the withheld row is the one row whose state
  can still change, so its count dims (`.stale-value`) and carries the
  recomputing cue under it, inside the count's own block
  (`.mapping-count > .recomputing-cue`, `aria-busy="true"` on the count):
  basis "provisional", word "recomputing" — "provisional · recomputing" /
  „vorläufig · wird neu berechnet". No other row carries the cue. **The
  dry-run release:** when the dry run finds every importable booking under
  the name already booked on the account its resolution leads to (a drifted
  re-export, an account renamed in both programs, the same file after a
  remembered mapping), the name is not unknown: the note goes, the row takes
  its resolution's prefill (with nothing new, #1168's read-only "No mapping
  needed" line, the choice riding as the hidden input), the hint drops it
  and the confirm unlocks — unless the operator chose for the row before the
  answer, whose choice stands. A dry run that stops (an ambiguous name a row
  needs, anywhere in the file) releases nothing. **A remembered former name
  still asks** while its export brings a new booking under it: the
  remembered remap writes `former_names` like a rename or a merge, which
  records no author, so the name vouches for nothing on its own; the row
  reads "N bookings already imported · 1 new", "Decide…", the note, the
  hint — by design, until a booking under the name has been imported.
- **Same-named securities are told apart the same way (the closing act,
  UAT-13).** Wherever the operator picks or names a security — the Risk rule
  dialog's subject list, the booking drawer's security list, the row menus
  of Securities and of Transactions — a security whose name another security
  of the same list carries adds, after a middle dot, its ISIN, else its
  ticker, else "no. <id>": the first feature present and different on every
  twin. Unique names are unchanged. Twins are exactly the case a security
  merge exists for, so the dialog that ends them is not the only place they
  can be told apart. *Amended 2026-10-08 (issue 1152; ADR-0050's amendment
  of 2026-10-07, point 6):* here and in the account options above, "carries"
  is "prints the same", the key of Components → Twin names
  (`SecurityNames.display_key/1`: NFC, whitespace runs as one space, case
  kept), so a picker and a table agree on which names are twins. The
  account guard and the import's resolution still compare names exactly;
  the tag is a value inside the anatomy drawn here, and no board changes.
- **A security row carries no catalog** *(2026-10-31; security review
  2026-10-12, H45, Sprint 21 γ7; board
  `mockups/ux-design-2026-10-27/02-imports-mapping`, pick Q1 B)*. **The
  row's line** (`.mapping-target__current`, 13 px, the name bold): a plain
  creation reads "Created as new: <name>" / "Wird neu angelegt: <name>" with
  the `.link-button` "Map elsewhere…" / "Anders zuordnen…"; a remap reads
  "Mapped to: <name> · <currency> · <ISIN>" / "Zugeordnet: …" with
  "Change…" / "Ändern…"; the choice rides as the hidden input
  `security[<key>][choice]`. **The picker** opens inside the row's target
  column only on that ask (`.mapping-remap`, a `role="group"` labelled "Map
  elsewhere: <name>"): **the search-and-pick list the merge dialog's first
  step draws, one shared anatomy** — the `.search-field` ("Search
  securities: name, ISIN, WKN or ticker", placeholder "Name, ISIN, WKN or
  ticker", debounced, server-side, at most 25 hits, nothing suggested before
  a search; the field belongs to a form of its own, so Enter searches and
  never submits the import), then `.merge-targets` with the legend "Map to"
  / "Zuordnen zu" and `.merge-target` radio cards (name; currency · ISIN or
  "no ISIN" · "created <date>"; bookings), "+ Create new: <name>" first and
  checked, then the hits; "No security matches." / "Kein Wertpapier passt."
  for a search without one; the basis line `.mapping-remap__basis` "The
  catalog is searched by name, ISIN, WKN and ticker; nothing is suggested."
  A pick closes the picker into the line, and the ISIN-change offer follows
  the chosen target as before. The plain creations' `<details>`
  (`#import-plain-creates`) carries the shell's `DisclosureState` hook: the
  server renders no `open`, and a patch removing the one the browser set
  would fold the section shut around an open picker. A decision row's
  search lists only securities its cards do not show, so no security
  stands twice in the row's radio group; a search that finds only those
  says "No other security matches." / "Kein anderes Wertpapier passt." **The keyboard keeps its place:** the opened
  picker's search field takes the focus as it mounts, and after a pick the
  row's "Change…" does (a decision row's "Search for another security…"
  after a pick from its search); at rest no control takes it. The cards,
  the picker's and a decision row's, are a `RemapCards` group: the arrow
  keys, Home and End move the focus between them without checking one (a
  native radio group would check on each arrow, and a check is a pick that
  closes the picker), Space or Enter picks the focused card, and Enter
  never submits the import form around them. **An open picker is throwaway
  state:** a reload or a language switch remounts the page from the parked
  preview and mapping, so it closes every open picker and drops its query
  and hits, while every choice made in one stays (it is part of the parked
  mapping). **A decision row's candidates are its
  cards**, "+ Create new" after them, nothing preselected ("Decide…" is gone
  from the security rows), and "Search for another security…" / "Anderes
  Wertpapier suchen…" opens the same search under them for the rare case
  that is neither. A #923 row (no decision needed) keeps its basis line and
  offers the remap on ask; it never says "Created as new". **The plain
  creations' summary follows the choice** (board 02, found while drawing
  3): a remapped row is not counted as new. No row renders a `<select>` of
  the catalog, so the page is bounded by the file's rows, not by rows ×
  catalog.
- **"+ Create new" for a name the guard refuses (G4b-A)** stays in the list,
  **disabled**, its own label saying why: "+ Create new: <name> — not
  possible: an account already has this name" / "a former name of
  <account>" / "the name of N accounts". Only a row with new bookings shows
  it so; a stored choice that points at a name taken since counts as not
  made. Nothing the list offers can fail the import at the end.
- **The rows the preview refused come first among the result's lists**
  *(2026-10-31; issue 1207 (2), Sprint 21 γ7; board
  `mockups/ux-design-2026-10-09/07-imports` ⑨)*, after only the
  correction left undone: `.import-skipped`, `data-role="refused-rows"`,
  "One row the preview refused was not imported:" / "%{count} rows the
  preview refused were not imported:" (a JSON file says "entry" /
  "entries": „2 Einträge, die die Vorschau abgelehnt hat, sind nicht
  importiert:"), then each row's message with its remedy, exactly as the
  parser warnings said it ("Entry 5: … — entry not imported. …"). A refused
  row the stored history already holds is not listed: it was imported
  before, and the correction section names it.
- **The bookings booked through a former name stand beside the former-ISIN
  line** *(2026-10-31; issue 962, Sprint 21 γ7; board
  `mockups/ux-design-2026-10-09/07-imports` ⑨)*: `.import-skipped`,
  `data-role="former-name-matches"`, "One booking booked through a former
  name:" / "%{count} bookings booked through a former name:" („3 Buchungen
  über einen früheren Namen gebucht:"), then one item per file name the
  prefill resolved through a former name of an account or a depot (ADR-0050
  §4), "“%{name}”, now %{account} · %{count} bookings" / „„Tagesgeld Extra“,
  jetzt Tagesgeld · 1 Buchung", the name and the account each in `<bdi>`.
  Only bookings the import made count, and a remap onto another account is
  the operator's choice, not a former name (the remembered names list it).
  The apply's result carries it (`former_name_matches`,
  `former_name_bookings`). **Real plurals** (board 07, found while drawing
  9): "One record matched via a former ISIN." / "%{count} records matched via
  a former ISIN." („Ein Datensatz über eine frühere ISIN zugeordnet."), and
  "One row collapsed onto the same resolved booking within this file." /
  "%{count} rows collapsed …" (a JSON file: "entry" / "entries"). **The done
  page's order:** the counts, the portfolio record a first import created,
  the correction left undone, the rows the preview refused, the former-ISIN
  line and the former-name matches, the manual mappings and the in-file
  collapses, then the unresolved, remembered, duplicate, set-balance,
  internal-transfer and unimportable lists, the cards and the actions.
- **The result adds three lists in `.import-skipped`'s existing form** (a
  muted sentence, then the rows): "Remembered for future imports:" with one
  line per name ("“X” is now a former name of Y.", "…and no longer of Z." for
  a move, or "was not remembered: it is the name of …"); the rows booked on
  or before a set balance a merge adjusted, each "Row N: <what> — set
  balance of <account> on <date>"; and the internal transfers skipped, each
  "Row N: <kind> <date> · <from> → <to>".
- **The skipped duplicates are grouped by the layer that caught them**
  (`.dup-group`, a `<details>` per layer with the count in bold tabular
  figures and the reason): identical rows of a re-import — the expected
  mass — stay **closed**; a retired hash and the economic layer stand open.
  Each row reads "Row N: <kind, date, security, amount, accounts>".
- **Every list of the done page names a row as the file shows it, in the
  page's words** *(2026-10-08; Sprint 20 PR α A5; board
  `mockups/ux-design-2026-10-07/01-import-preview`, found while drawing 1)*.
  A refund split off a row is named by that row and its kind — "Row 7 (Tax
  refund)" / "Zeile 7 (Steuererstattung)" — never by its internal id
  ("7.tax_refund.1"), and among the records already booked it is described
  like any row ("Steuererstattung 16.03.2026 · Synthetic AG · 1,00 EUR ·
  Test-Cash"), not as "a row of the file". The unimportable records head
  with a real plural, "Skipped one unimportable record:" / "Skipped
  %{count} unimportable records:" ("Ein nicht importierbarer Datensatz
  übersprungen:" / "%{count} nicht importierbare Datensätze übersprungen:"),
  and each reason is the page's, read off the entry
  (`Imports.unimportable_reason/1`), never the applier's English with a
  ledger field: "<Kind> without an amount — nothing to book" / "<Art> ohne
  Betrag — nichts zu buchen", "<Kind> is never imported" / "<Art> wird nie
  importiert", and for a refund whose row was not imported "the row itself
  was not imported" / "die Zeile selbst wurde nicht importiert".
  **The records no security resolves for** head with a real plural too,
  "One record could not be resolved to a security and was not imported:" /
  "%{count} records could not …" ("Ein Datensatz konnte keinem Wertpapier
  zugeordnet werden und wurde nicht importiert:" / "%{count} Datensätze
  konnten … wurden nicht importiert:"), and say why in the page's words
  *(amended 2026-10-08, the α closing act; read off the result's `cause`,
  the result's English `reason` unchanged)*, naming securities by name in
  the page's quotes, never by record number or ADR: "a likely match,
  “Foo AG”, differs on a stronger identifier — possibly an ISIN change not
  recorded yet" / "ein wahrscheinlicher Treffer, „Foo AG“, weicht bei einem
  stärkeren Identifikator ab — möglicherweise ein noch nicht erfasster
  ISIN-Wechsel"; "different identifiers point at different existing
  securities: “A” and “B”" / "verschiedene Identifikatoren zeigen auf
  verschiedene bestehende Wertpapiere: …"; "2 existing securities share
  this identifier: WKN" (or "ticker and currency", "name and currency") /
  "2 bestehende Wertpapiere teilen diesen Identifikator: WKN" ("Ticker und
  Währung", "Name und Währung"); and "creating it would leave strategy
  configuration (category assignments or position targets) stranded on: …"
  / "das Anlegen würde Strategie-Konfiguration (Kategorie-Zuordnungen oder
  Positionsziele) stranden lassen auf: …".

## Amendment 2026-09-26 — The author of a policy rule *(Sprint 16 pick G12.1-A, E25 S7, G30)*

Board `mockups/ux-design-2026-09-24/12-e25-new-marks`, G12.1 variant A (the
owner's pick, plan D-5), as built in `PortfolixirWeb.RiskLive` and
`PortfolixirWeb.Risk.PolicyRuleDialog`. Every rule version stores its author,
derived from the write's actor: the Risk page writes as the operator, an API
or MCP token as the agent (decision T-8).

- **The word, only at the exception.** A finding whose version in force the
  agent wrote ends its words line (`.policy-rule__words`) with "· Agent", the
  research log's word for the same fact ("#16 · 22.09.2026 · Agent"). A
  hidden lead (`.visually-hidden`: "Version in force by:" / "Version in Kraft
  von:") tells a reader what the word is. The operator's own rules carry no
  word, so a portfolio without the agent's rules reads exactly as before.
- **Scheduled and retired rules alike.** The muted line of a scheduled rule
  (its coming version) and of a retired rule (its last version) ends with the
  same "· Agent", hidden lead "Version by:" / "Version von:".
- **No badge, no colour.** Every pill in the findings table is taken:
  `.badge--neutral` is "met", dashed means undetermined, accent means "yours"
  and warning is a severity. The word stays in the muted line, survives
  forced colours as text and wraps with its line at 390 px.
- **The dialog.** Every entry of the version list names its author after the
  severity: "· Operator" or "· Agent". A version stored before authors
  existed and without a journaled creation names none.
- **A rename moves the name's own mark** *(amended 2026-10-29, Sprint 21
  board `mockups/ux-design-2026-10-27/03-author-marks` ①, security review
  H14, T-16; it replaces "a rename is no version and moves no mark")*: the
  name carries "Agent" when the agent gave it, the words line when the agent
  wrote the version in force; each with its hidden lead. The name's mark
  (`[data-role="policy-rule-name-author"]`, from the rule's `name_author`)
  follows the name's button, outside it, in the words line's voice (12 px,
  `--color-text-muted`, no wrap inside "· Agent"), hidden lead "Named by:" /
  "Name von:"; the scheduled and retired lists carry it after the name's
  link; the dialog's head line names "Named by: Agent" where the agent named
  the rule. The mark is the current name's author; the journal keeps every
  rename.
- **The title stays "Own rules".** It sets the portfolio's rules apart from
  the lens's generic thresholds (ADR-0049 §7), not from the agent.
- **The other places the mark stands** *(amended 2026-10-29, Sprint 21
  board `mockups/ux-design-2026-10-27/03-author-marks` ② and ③, security
  review K12, T-16)*: the Tax page's statement heads, its allowance-order
  list and summary, and the trim budget's basis line (Components → Tax
  budget). The same anatomy everywhere; in a comma list the word takes
  parentheses after what it covers.

## Amendment 2026-09-26 — Stored text with invisible characters *(Sprint 16 pick G12.2-B, E25 S7, G20)*

Board `mockups/ux-design-2026-09-24/12-e25-new-marks`, G12.2 variant B (the
owner's pick, plan D-5), as built in `AppShell.invisible_text_note/1`. Every
writer now refuses the characters an operator cannot see (tag characters,
bidirectional controls, the other invisible format characters, runs of
variation selectors); the note marks a row stored before that rule.

- **One note, whatever the count.** An `attention` data note
  (`AppShell.data_note`, glyph, word and colour) where the stored text
  renders: "The text contains 2 invisible characters." or, for a name, "The
  name contains 1 invisible character." It carries no live-region role; a
  list of entries is one region, as rule 4 of the data note says.
- **The remedy is a child of the note.** A research entry or the thesis:
  "The log only appends: an entry that supersedes this one carries the text
  without them." and the link-button "Append an entry that supersedes #n",
  which preselects the entry in the append form's "Supersedes". A security's
  name: "Typed in anew, it is clean." and "Edit master data", the head's own
  action once more. Where the text is edited in place (a booking's notes, a
  rule's name and note, a view's, a bucket's and a category's name) the
  sentence alone; an appointment's note says it is corrected over the API or
  MCP, since the page has no appointment edit.
- **The text behind a disclosure.** `details.perf-table-disclosure`, "Text
  with the characters made visible" / "Name with …", closed by default,
  holding each affected text as a `p.mono` with every such character spelled
  `[U+XXXX]` — the spelling the MCP companion hands the agent. **The one
  `app.css` rule of the pick:** `.data-note__body .mono { margin:
  var(--space-1) 0 0; white-space: pre-wrap; overflow-wrap: anywhere; }`, the
  wrap `.research-entry__body` has, so line breaks stay and a run of escapes
  cannot overflow the note at 390 px.
- **Where it stands.** In the research entry under its body (body and
  invalidation condition counted together) and under the thesis text; in an
  appointment under its note; under the security detail pane's head; in the
  booking drawer above "Costs and note", which then stands open, and in its
  split state (G12.3-A), which has no such disclosure, above the open Notes
  field (the Sprint 16 closing act); in the rule
  dialog under its first hint (the name and the version's note, each its own
  note); after the inline rename form of a view, a bucket and a category;
  in the rename dialog of a cash account or a depot (Lane L5a, G1-A above)
  after its form, following the field, and — the one list that is marked —
  inside its open "Former names" disclosure, above the list, when a former
  name carries such characters (Sprint 18 H8.5 = A, issue 966; see that
  amendment). Other lists, selects, headings and the history's "Notes"
  column stay unmarked.
- **Stored text inside running text is isolated in `<bdi>`**: the stored
  subject of a rule's words line, a retraction's reason in the thesis card,
  and in the rule dialog the rule's name in its heading and the view's name
  in its first hint (the S7 review round), so a direction control reorders
  at most the stored text. The translated sentence is split around its
  placeholder before the stored text is put in. No picture changes by it.
  Since Sprint 18 (H8.8, issue 968) the results and dialog headings that
  name a stored name are isolated too, through one shared helper
  (`PortfolixirWeb.StoredText`); see that amendment.

## Amendment 2026-09-26 — The error page follows the theme *(the Sprint 16 closing act; board 11 part 4, E25 S2, F68)*

Board `mockups/ux-design-2026-09-24/11-security-visible-states`, part 4,
draws the error page as `PortfolixirWeb.ErrorView`'s one status line
("403 · Zugriff verweigert") in the browser's default rendering: no
stylesheet, so a white page in a dark app. The closing act's screenshot pass
found the dark capture identical to the light one. The conformance repair
keeps the board's content and changes only what every page owes the theme:

- **A document, not bare text:** `<html lang>` in the page's language, both
  colour schemes declared (`color-scheme: light dark`), `app.css` for the
  tokens `body` already sets (background, text colour, font), and the root
  layout's theme script for the stored light, dark and accent choice. An
  error page may carry the static policy, which admits no inline script, so
  the script is served as `/theme-boot.js`, the very code the layout runs
  inline under its nonce (a test holds the two equal).
- **The line alone, on the side gutter:** `main.error-page` (`margin: 0;
  padding: var(--space-4)`) holds the status line and nothing else. A
  designed error page (a layout, a remedy sentence, a way back) stays the
  separate decision the board names.

## Amendment 2026-10-01 — Trades: the facet, the p. a. column, the unmatched sells and the Overview card *(Sprint 17 pick G1-A, issue 984)*

Board `mockups/ux-design-2026-10-01/01-trades-reach`, variant A (the plan's
D-9 pick, adopted by the planning PR's merge), as built in
`PortfolixirWeb.IncomeLive` (the facet) and `PortfolixirWeb.DashboardLive`
(the card). The rules ① to ⑥ of the board's `#proposal` are in `app.css`
under "Trades: reach, the p. a. column and the unmatched sells".

### The facet is "Trades"

- **The switch reads "Trades"**; the URL stays `/cashflow?tab=realized`, so
  links and bookmarks hold. The subtitle names the facet (UX-DR21):
  "Abgeschlossene Trades und ihr realisiertes Ergebnis".
- **The matcher's scope is stated once**, in the facet's opening basis line:
  "Beträge in EUR · FIFO je Wertpapier · alle Depots". The list's own basis
  line (below) does not repeat FIFO or the scope — the board found the two
  lines saying it twice.
- **The top bar reads "Trades" while the facet is open** *(2026-10-07, issue
  1082, Sprint 19 PR γ U2; board `mockups/ux-design-2026-10-04/04-trades`,
  pick J4 A; plan D-4)*. The page title (`#app-topbar-title`, the `h1` of the
  top bar's `aria-live` region) follows the facet, so switching to it
  announces "Trades", and at 390 px, where the subtitle is hidden, the page
  still carries its name. The other three facets keep "Cashflow": titling
  "Erträge" over the "Cashflow" tab would reopen the ambiguity the
  information architecture closed. Nothing else moves: the sidebar marks
  "Vermögen", the area tab reads "Cashflow", the switch reads "Trades" and
  the route stays `/cashflow?tab=realized`. A sidebar entry with its own
  route (J4 C, Sprint 17's G1-B) stays a later option, its costs listed on
  the board. The precedent is the classification page, titled with its
  tree's name.
- **"Realisiert gesamt" is signed** *(2026-10-07, board 04, found while
  drawing 1)*: the lead figure prints with its sign ("-728,00", "+60,00") in
  its gain/loss colour (`.stat .is-positive` / `.is-negative`, issue 637's
  rule); a total that reads "0,00" has no sign and stays in body ink
  (`.is-flat`) — never the accent `.stat strong` gave an unsigned
  magnitude (body ink since rule C, 2026-11-03). The sign and the colour are decided on the figure as
  displayed, rounded to its two places (`Format.displayed_sign/2`), so a
  total of 0,004 reads "0,00" in body ink, never in the gain colour. Hit
  rate and holding period are magnitudes and keep the accent.
- **The currency note names the exchange rate** *(2026-10-07, board 04,
  found while drawing 2)*: "1 Verkauf konnte nicht konvertiert werden — kein
  gespeicherter Wechselkurs an seinem Schlussdatum — …", and the facet's ⓘ
  says "Wechselkurs" too, as the Overview card that sends readers here does
  ("Kurs" is a quote). The other two facets' notes are not changed here.

### The p. a. column

- **Position:** directly left of Result, a `.num` column headed "p. a.". No
  ⓘ in the header: `.data-table-wrapper` is its own scroller and would clip
  it.
- **The figure:** the trade's annualized return (`annualized_return`, the
  money-weighted return per year of the trade's own flows, in the trade's
  currency, like the percent under the result it annualizes) as
  ~~`Format.percent` with one decimal and the percent sign~~, in its sign
  colour (`td.trade-pa.is-positive` / `.is-negative`). **Amended 2026-10-07
  (issue 1089, Sprint 19 PR γ U2; board `mockups/ux-design-2026-10-04/04-trades`,
  before/after):** `Format.signed_percent` with one decimal and the percent
  sign glued on — "+17,8%", "-20,0%", the Overview card's form. The
  Accessibility Floor's explicit sign (UX-DR7) outranks the H1 line that kept
  these cells unsigned; the merge of the Sprint 19 plan adopted the reversal.
- **Every figure of the row is signed** *(2026-10-07, issue 1089)*: the
  Result cell prints the result in the base currency through
  `Format.signed_decimal` ("+420,00 EUR") and its percent through
  `Format.signed_percent` ("+42,0%"); a loss keeps its "-". Cost and
  proceeds are magnitudes and stay unsigned.
- **A figure's sign and its colour are decided on the figure as displayed**
  *(2026-10-07, the Sprint 19 PR γ U2 review)*: the value rounded to the
  places it is printed at — two for money (`Format.displayed_sign/2`), one
  for a percent (`Format.displayed_percent_sign/1`). A figure that reads
  zero is directionless: no sign from either side ("0,00", "0,0%", never
  "+0,0" or "-0,00") and `is-flat` instead of a gain or loss colour, in the
  table cells, the phone row's figures and the KPI alike — a break-even
  trade, and a result of a fraction of a cent, read the same. `is-flat`
  carries no colour rule of its own here; the cell keeps its ink.
- **The threshold** is the trade's own holding period, the "Haltedauer"
  cell of the same row: from 365 days the figure, below it the dash. The two
  can never disagree.
- **The dash** (`.trade-pa--na`, rule ①): a muted "—", `aria-hidden`, with
  `cursor: help`; the reason rides the cell's `title` ("Unter einem Jahr
  Haltedauer nicht annualisiert") and a `.visually-hidden` sentence ("nicht
  annualisiert, unter einem Jahr Haltedauer"). A trade held long enough
  whose flows no rate solves (a total loss) carries the same dash with its
  own reason ("Keine annualisierte Rendite: kein Zinssatz löst die
  Zahlungen dieses Trades").
- **Sign colour in this table** (rule ⑥): `#realized-trades-table
  td.is-positive / td.is-negative` restored the colour that `.data-table
  tbody td { color }` took from the bare classes, for p. a. and Result alike;
  `#realized-trades-table td.trade-pa--na` does the same for the muted dash,
  which printed in the text colour (closing act γ D4). *Since Sprint 18
  (issue 1010, pick H4) the sign half is the general `.data-table
  td.is-positive / .is-negative` and the scoped copy is gone; the dash line
  stays — see Amendment 2026-10-03.* *Amended 2026-10-08 (issue 1142):* the
  dash line is the general `.data-table td.trade-pa--na` too, and a trade on
  no cost basis carries the dash in its Result sub-line and p. a. cell — see
  Amendment 2026-10-08 — A return on no cost basis.
- **A reading table** (rule ⑦, settled by the story as board 01 left it,
  closing act γ D9): `.data-table-wrapper > #realized-trades-table {
  min-width: 0 }`, the `.num` cells `nowrap`, the security cell at least 12ch
  and `overflow-wrap: anywhere` — it fits its wrapper and the name and the
  dates wrap, so Result stays in view at 1280 px with the sidebar open
  (before: 1159 px of table in a 1002 px scroller, Result out of view with
  no cue). UX-DR15's scroller stays the fallback, as for the merge records.
  The header "p. a." prints "P. A." under the thead's uppercase, like every
  header of the app's tables; kept.

### The list's basis line

`p.summary-basis[data-role="trades-basis"]` directly under the list (rule
②: 12 px, muted, no margin — `.summary-basis` had no context-free rule, so
the rule is scoped to `#realized-trades > .summary-basis` and the card;
since Sprint 18 the context-free rule exists, issue 1011, and the scoped one
repeats it):
"Einlieferungen eröffnen keinen Lot · Gebühren und Steuern in Einstand und
Erlös · Erträge während der Haltedauer nicht enthalten · p. a. erst ab 365
Tagen Haltedauer". It renders whenever the list or the unmatched-sells note
does, because it is the limit that note points to (UX-DR26).

*Amended 2026-10-07 (issue 1089, Sprint 19 PR γ U2; board
`mockups/ux-design-2026-10-04/04-trades`).* The line names **both** limits of
p. a., because a trade held long enough whose flows no rate solves (a total
loss) has none either: "… · p. a. erst ab 365 Tagen Haltedauer und nur, wo ein
Zinssatz die Zahlungen löst" (English "… · p. a. only from 365 days of holding
and only where a rate solves the flows"). The phone row's "gesamt" points
here for both reasons.

### The unmatched-sells note

- **What:** the sells the FIFO matcher could not pair with a buy, wholly or
  in part — shares that arrived by an inbound delivery open no lot — whose
  unmatched quantity is in no figure; a matched part of the same sell is a
  trade row like any other (closing act γ).
- **Where:** an `attention` data note (UX-DR17) leading `#realized-trades`,
  after the currency-exclusion note when both appear, before the three
  figures (UX-DR25: named where the total is read).
- **Words:** "2 Verkäufe haben für ihre ganze Stückzahl oder einen Teil
  davon keinen zugeordneten Kauf (z. B. aus Einlieferungen): Diese Stückzahl
  ist in keiner der drei Kennzahlen, keiner Zeile und nicht in der Matrix
  enthalten."
- **The disclosure:** `details.perf-table-disclosure`, closed by default,
  summary "Die 2 Verkäufe" ("Der Verkauf" for one), holding `.excluded-list`
  (rule ⑤): a grid of three aligned columns — security, date
  (`Format.date`), quantity ("15,0000 Stück"), the last two right-aligned in
  tabular figures. **Under 560 px** the security takes its own line and the
  date and quantity sit beneath it — the board drew the note at desktop width
  only, and at 390 px the two unwrapping figures squeezed a long name into a
  four-line column. *Amended 2026-10-07 (issue 1074, Sprint 19 PR γ U2):*
  the quantity's word follows U1's count rule through `ngettext` — one unit
  is a unit, any other quantity, a fraction included, is units — so English
  reads "1.0000 unit" and "15.0000 units"; German keeps "Stück" in both
  forms. The count is the quantity as displayed, rounded to its four places:
  a quantity of 0.99996 reads "1.0000 unit", as its digits say.
- **No remedy control** (UX-DR25 clause 3): nothing on the page can supply
  the missing buy.

### The trades phone row *(UX-DR27)*

Under 560 px `#realized-trades-table-wrapper` is `display: none` (the phone
lists' 560 px block) and `#realized-trades-phone-rows` shows: the
transactions shape, two children (rule ③), no logo, no kebab. The body is
the name (600, wrapping) linking to the security's Trades tab over "gekauft
→ verkauft · N Tage"; the figures are the result in the base currency (14
px/600, sign colour) over the period return and, from 365 days, " · x,x %
p. a." (12 px muted, each signed number in its colour). ~~A shorter trade
shows no dash on the phone; the basis line under the rows says why.~~

*Amended 2026-10-07 (issue 1089, Sprint 19 PR γ U2; board
`mockups/ux-design-2026-10-04/04-trades`, before/after).* Every figure
carries its sign: "+420,00 EUR" over "+42,0% · +17,8% p. a.". A trade without
p. a. — under 365 days of holding, or one no rate solves — shows no dash on
the phone; its period return ends in the Overview card's word, "-38,9%
gesamt" / "-100,0% gesamt" (English "total"), the word outside the coloured
figure, and the basis line under the rows names both reasons.
*Amended 2026-10-07 (the PR γ closing act, first-look persona; issue 1089's
"says why at every width"):* such a row also carries the table dash's own
reason as a visually hidden sentence after its figures
(`span.visually-hidden[data-role="pa-absent"]`: "nicht annualisiert, unter
einem Jahr Haltedauer", or "keine annualisierte Rendite, kein Zinssatz löst
die Zahlungen dieses Trades"), so a screen reader at 390 px hears why this
trade has no p. a., as it does on the table row at 1200 px. No rendered
difference: measured at 390 px, Tamarisk's row is 59 px tall and
pixel-identical before and after; the visible "why" stays the basis line.

### The Overview card "Abgeschlossene Trades"

- **Placement:** under the KPI strip, before "Ziel-Abweichungen" — the
  fifth block of UX-DR2 (amended 2026-10-01). It lists **results, not
  activity**: ADR-0022 §7 dropped the raw recent-activity feed, and a sale
  appears here for what it realised, never as a booking.
- **Head:** the `h2` and, in the same `.section-head` row, the
  `.kpi-summary__link` "Alle Trades →" to `/cashflow?tab=realized` (the
  pattern of "Alle Kennzahlen → Bestände"); at 390 px the link wraps under
  the heading, right-aligned, as the board drew. The head has no bottom
  margin (rule ④).
- **Basis line** (rule ②): "Die 5 zuletzt abgeschlossenen · Ergebnis in
  EUR · FIFO über alle Depots, unabhängig von der Ansicht · p. a. erst ab
  365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst" —
  counting the rows the card shows ("Der zuletzt
  abgeschlossene · …" for one; closing act γ n3). The card covers every depot while the rest of the
  Overview follows the selected view, and the line says so. *Amended
  2026-10-31 (issue 1171, Sprint 21 γ1; board
  `mockups/ux-design-2026-10-09/01-overview` ⑤):* the line names both limits
  of p. a., the facet's clause word for word (English "… · p. a. only from
  365 days of holding and only where a rate solves the flows"), because a
  trade held past 365 days that no rate solves (a total loss) shows its
  period return, "-100,0% gesamt", and otherwise read as the card breaking
  its own rule.
- **Rows:** at most five, newest close first, the `.attention-list` of "Off
  target" and "Due": each `a.attention-item[data-role="closed-trade"]` to
  the security's Trades tab, the name over "verkauft 22.09.2026 · 568 Tage";
  the figure slot right-aligned on two lines (rule ④) — the signed result
  with its currency suffix, in its sign colour, over "+10,0% p. a." where
  the trade has an annualized return, else "+8,0% gesamt" (the period
  return) — under 365 days of holding, and where no rate solves the flows (a
  total loss reads "−100,0% gesamt"; the reason rides the facet's dash, not
  the card). The percent is the app's `Format.percent` with the sign glued
  on, no space before "%", as everywhere else (γ n12). The slot
  does not wrap at 390 px; the name may.
- **States:** *pending* — the head and the block skeleton
  (`.section-skeleton`, `aria-busy`, no cue: a sub-second read, UX-DR20),
  only where a sell is booked; *a sale the rates cannot convert* — an
  `attention` note under the head naming it ("1 Verkauf ohne gespeicherten
  Wechselkurs an seinem Schlussdatum fehlt bei den Trades: …" — an exchange
  rate, not a price, γ n4), pointing to the
  backfill under "Alle Trades", where the control is; *absent* — no closed
  trade and no such sale, like "Fällig" without a date, and from the first
  paint when no sell is booked; *failed* — a `problem` note in the card.
- **What it does not carry:** the unmatched-sells note. A sell with no
  matched buy is no trade, so it is not missing from the five; the facet
  names it where the totals are read.

### The security's Trades tab: the closed trades *(Sprint 18 pick H1, issue 1029)*

Board `mockups/ux-design-2026-10-02/01-trades-tab-pa`, "after" (before/after,
no variant), as built in `PortfolixirWeb.SecuritiesLive`
(`trades_tab_panel/1`). Every row of the facet and of the card links here,
and since Sprint 18 the figure they show is on the page they land on — the
human view of `GET /api/v1/securities/:id/trades`'s `annualized_return`. The
board's rules ① to ④ are in `app.css` under "The security's Trades tab".
The open-lots table above is unchanged.

- **Section order:** the heading "Abgeschlossene Trades (FIFO)", the
  unmatched-sells note when there is one, the table
  (`#detail-closed-trades-table-wrap > #detail-closed-trades-table`), the
  phone rows, the basis line. The heading renders whenever there is a closed
  trade or an unmatched sell.
- **Columns:** Eröffnet · Geschlossen · Stückzahl · Ø Kauf · Ø Verkauf ·
  Tage · **p. a.** · Realisierter G/V · %. "p. a." is a `.num` column
  directly left of the result, with "Tage", the threshold it is judged by,
  directly left of it — the facet's placement. No ⓘ in the header: the
  wrapper is its own scroller. *Amended (Sprint 21 α11, issue 1213; board
  `mockups/ux-design-2026-10-09/09-money-states`, pick N9 A):* "Realisierter
  G/V" names the trade's currency at **every** width, a `<small
  class="value-suffix">` after the figure ("+98,89 USD"), as the phone row
  does: since the ADR-0015 amendment of 2026-10-09 a closed trade is in its
  sale's currency, so two trades of one security can be in two currencies.
  A dash carries no suffix. Ø Kauf and Ø Verkauf stay bare, in the result's
  currency.
- **"p. a." is one word:** on this tab the header, the phone row's
  "· +10,7% p. a." and the basis line set the abbreviation with a no-break
  space (U+00A0, in the gettext msgids and the German msgstrs), so it never
  breaks between "p." and "a." — the basis line did at 1280 px on the German
  page (repair R6, board
  `mockups/ux-review-2026-10-03/01-contribution-repairs`). The facet and
  the Overview card share the plain "p. a." message and are outside that
  repair.
- **The figure:** `annualized_return`, in the trade's currency like the "%"
  beside it, **signed** with one decimal and the percent sign glued on
  ("+10,7%", "-3,6%"), in its sign colour (`td.trade-pa.is-positive` /
  `.is-negative`). Signed because every figure of this table is signed and
  the Overview card signs the same figure; ~~the facet's p. a. cells stay
  unsigned, the board's stated doubt settled for this table only~~.
  **Amended 2026-10-07 (issue 1089, Sprint 19 PR γ U2; board
  `mockups/ux-design-2026-10-04/04-trades`):** the facet's p. a. cells are
  signed too — the Accessibility Floor's explicit sign outranks this line,
  and the merge of the Sprint 19 plan adopted the reversal. One formatter,
  `Format.signed_percent`, signs the figure on the tab, the facet and in
  `signed_pa/1`.
- **The dash:** the facet's (`.trade-pa--na`, muted, `aria-hidden`,
  `cursor: help`), with the same two reasons in the `title` and the same
  `.visually-hidden` sentences — under 365 days of holding, and "Keine
  annualisierte Rendite: kein Zinssatz löst die Zahlungen dieses Trades"
  for a trade held long enough whose flows no rate solves (a total loss).
- **Sign colour** (rule ①): `#detail-closed-trades-table td.trade-pa--na`
  restores the muted dash that `.data-table tbody td { color }` takes from
  the bare class. *(Amended 2026-10-08, issue 1142: the general
  `.data-table td.trade-pa--na` replaced this scoped copy.)* The sign colour of p. a., the result and "%" — and of the
  open lots above — is the general `.data-table td.is-positive /
  .is-negative` of issue 1010 (pick H4, Amendment 2026-10-03), which made
  this rule's two sign lines redundant; they are gone. *Amended 2026-10-07
  (the Sprint 19 PR γ U2 review):* every signed cell of the tab — the open
  lots' four amounts and their "%", the closed trades' p. a., result and
  "%", the phone row's figures — takes its class from the figure it shows,
  rounded to its places, as on the facet; a figure that reads zero is
  unsigned and `is-flat`, and the "%" columns take their colour from the
  percent itself, no longer from the amount beside it.
- **The unmatched-sells note** (rule ②, UX-DR25): the facet's `attention`
  data note (`#detail-closed-trades-note`, `data-role="trades-unmatched"`),
  leading the section where the quantity is missing, in the facet's words
  adapted to the tab: "2 Verkäufe haben für ihre ganze Stückzahl oder einen
  Teil davon keinen zugeordneten Kauf (z. B. aus Einlieferungen): Diese
  Stückzahl ist in keinem abgeschlossenen Trade enthalten." ("1 Verkauf hat
  … (z. B. aus einer Einlieferung) …" for one). Its closed disclosure "Die 2
  Verkäufe" ("Der Verkauf") lists each sell, newest first, as date ·
  quantity ("12,0000 Stück") in `.excluded-list` — **two columns at every
  width**, because the security is the page's own. No remedy control. It
  replaces `.detail-tab-warning` ("möglicherweise fehlen Daten"), whose rule
  is gone with its last user.
- **The basis line** (rule ③, UX-DR26): `p#detail-closed-trades-basis`, the
  pane's own `.detail-tab-hint` voice with a top margin: "Über alle Depots ·
  Einlieferungen eröffnen keinen Lot · Gebühren und Steuern im G/V, nicht in
  Ø Kauf und Ø Verkauf · Erträge während der Haltedauer nicht enthalten ·
  p. a. erst ab 365 Tagen Haltedauer". It differs from the facet's line in
  one link: this table shows gross average prices, not cost and proceeds. It
  renders whenever the table or the note does. *Amended 2026-10-07 (issue
  1089, the Sprint 19 PR γ U2 review):* the line names both limits of p. a.,
  as the facet's does — "… · p. a. erst ab 365 Tagen Haltedauer und nur, wo
  ein Zinssatz die Zahlungen löst" (English "… · p. a. only from 365 days of
  holding and only where a rate solves the flows"), "p. a." with its
  no-break space — because the phone row of a long trade no rate solves (a
  total loss) shows its period return alone and points here.
- **Only delivered-in shares sold** (state N1): the heading, the note and
  the basis line, no table. The empty sentence ("erfasse zuerst Käufe und
  Verkäufe") is kept only for a security with no trade, no open lot and no
  unmatched sell.
- **Under 560 px** (rule ④, UX-DR27): the wrapper is hidden by the phone
  lists' 560 px block and `ul#detail-closed-trades-phone-rows` shows the
  facet's trades row **without the name**, which the page already says —
  two children, no logo, no kebab: "06.02.2023 → 18.06.2025" over
  "30,0000 Stück · 863 Tage"; on the right the result with the trade's
  currency ("+502,20 EUR", 14 px/600, sign colour) over "+27,1% · +10,7%
  p. a." (one decimal, signed, each number in its colour). Under 365 days, or
  with no rate, only the period return; no dash on the phone, the basis line
  says why. Ø Kauf and Ø Verkauf are not on the phone, as cost and proceeds
  are not on the facet's. *(Board 04 drew the tab's row without the facet's
  "gesamt"; the tab keeps it so.)* The quantity follows U1's count rule
  through `ngettext` (issue 1074), counted on the quantity as displayed:
  English "1.0000 unit", "10.0000 units". *Amended 2026-10-07 (the PR γ
  closing act, first-look persona):* a row without p. a. carries the table
  dash's reason as a visually hidden sentence after its figures, as the
  facet's row does (`data-role="pa-absent"`), so a screen reader hears why
  at 390 px as at 1200 px; the row is pixel-identical (58 px), and the
  visible "why" stays the basis line.
- ~~**Kept as built:** the tab's dates stay ISO (`Date.to_iso8601`), the note's
  list and the phone rows included, and the table's "%" column keeps its two
  decimals and its spaced sign ("+27,07 %"), so the same return reads
  "+27,1%" in the phone row. Aligning both with `Format.date` and
  `Format.percent` is a follow-up outside this pick.~~ **Amended 2026-10-07
  (issue 1060, Sprint 19 PR γ U2; board `mockups/ux-design-2026-10-04/04-trades`,
  before/after):** that follow-up is built. Every date of the tab goes
  through `Format.date` — the open lots' "Eröffnungsdatum", the closed
  trades' two dates, the note's list and the phone rows ("14.03.2024";
  English keeps ISO) — so an ISO date no longer breaks at its hyphen on the
  phone. Both "%" columns, the open lots' and the closed trades', print one
  decimal with the sign glued on ("+18,7%", "+27,1%", "-5,1%") through
  `signed_pa/1`, the form of the p. a. column beside them, so the spaced
  "%" no longer wraps onto its own line in the narrow column. The pane's
  head ("Letzter 61,85 (2026-10-01)") is not part of the tab and not part of
  this repair.

## Amendment 2026-10-01 — Accounts & depots: the merge records *(Sprint 17 pick G2-A, Lane V1, ADR-0050 §12)*

Board `mockups/ux-design-2026-10-01/02-merge-records`, variant A (plan D-9,
silence adopts it). Built in `PortfolixirWeb.PortfolioAccounts.MergeRecords`
and placed by `PortfolixirWeb.PortfolioAccountsLive`. It is the operator's
view of `GET /api/v1/merges` and reads the same figures
(`Portfolixir.Lifecycle.manifest_summary/1`): what only the view knew would
be the two-way gap in the other direction.

- **Placement.** A section of its own after "Depots and cash accounts" and
  before the compatibility records, which stay the page's last block: an h2
  ("Merges") and Cash flow's `.section-disclosure` with its chevron,
  **collapsed**. The summary names what opens: "5 entries · latest
  30.09.2026"; at the API's default page it reads "the newest 100 · latest …"
  (UX-DR26). Under it the hint "What each merge moved, the newest first."
  One list for all three kinds, in the API's order and size
  (`inserted_at:desc,id:desc`, 100).
- **The row** (`.data-table.merge-records-table`, a reading table: it fits
  its wrapper, its cells wrap, UX-DR15's scroller stays the fallback): Date
  (the host's calendar date, `Format.date`) · Kind (cash account, depot,
  security) · Source → target · Result · By. The source is muted, **never
  struck** — the row is gone, its name lives on as a former name of the
  target (§4). The target carries the link treatment at rest (G7-A): an
  account or a depot jumps to its band on this page, a security opens its
  page. A reader hears "into" for the arrow (`.merge-route`'s rule). A target
  a later merge took away is its recorded name, muted, over "now in <live
  end>" (a link, `target.merged_into`, the name read from the page's own
  rows); a target deleted since is "a depot (cash account, security) deleted
  since", italic, no link; a target merged on into a row deleted since reads
  its name over "now in a depot deleted since". By is "Operator" or "Agent",
  G12.1-A's words (a token writes as the agent); `actor_label` stays unshown
  until tokens carry names people chose (FU-6).
- **The result** is a `<details class="merge-manifest">` whose summary is the
  confirmation's own phrase: for an account or a depot "142 bookings moved,
  6 removed", for a security "21 bookings moved, 1 duplicate removed, 1
  split collapsed, 380 quotes added, 2 settings dropped" (the collapsed
  split since Sprint 18 H8.7, issue 1032). A part that is zero is left out,
  the moved bookings never. Opened, a `<dl class="merge-manifest__counts">` names
  one line per table with a figure other than zero, then the choice and the
  check, and the basis line "Counted from the merge's record; every single
  row is in the audit journal." Every manifest key has a fixed label; a raw
  key never reaches the screen, and a meta-test fails a key the three merge
  writers emit without one (`MergeRecords.labelled_paths/0`):

  | Line (de) | Reads `manifest_summary` | Value (de) |
  |---|---|---|
  | Buchungen | `transactions.moved`, `.deleted`, `.deleted_by_reason.*` | "N verschoben", then per reason "N Duplikat(e) entfernt", "N interne Umbuchung(en) entfallen", "N gesetzte(r) Salden/Saldo desselben Tages entfallen", "N Split(s) zusammengelegt" |
  | Gesetzte Salden | `transactions.restated`, `restated_anchors` | "N angepasst · N gelten jetzt für beide Konten" |
  | Verknüpfte Depots | `securities_accounts.repointed` | "N zum Ziel verschoben" |
  | Kurse | `quotes.moved`, `.dropped` | "N ergänzt · N verworfen, das Ziel hatte an diesen Tagen einen" |
  | Klassifizierungen | `category_assignments.moved`, `.dropped` | "N Zuordnungen verschoben · N entfallen" |
  | Positionsziele | `position_targets.moved`, `.deleted` | "N verschoben · N entfallen" |
  | Termine | `security_events.moved`, `.possible_duplicates` | "N verschoben · N jetzt möglicherweise doppelt" |
  | Splits | `split_events.source`, `.target` | "N der Quelle · N des Ziels" |
  | Buckets der Position | `position_bucket_overrides.carried`, `.dropped`, `.cleared` | "N übernommen · N entfallen · N beim Ziel geleert" |
  | Bucket-Zuordnungen | `cash_account_buckets.removed`, `securities_account_buckets.removed` | "N entfernt" |
  | Frühere Namen | `former_names.appended`, `.not_kept` | "N übernommen · N nicht übernommen" |
  | Frühere ISINs | `identifier_aliases.reassigned` | "N übernommen" |
  | Stammdaten | `identifiers.adopted`, `.differences` | "N Felder übernommen, das Ziel hatte keine · N abweichend, die des Ziels gelten"; *amended 2026-10-08 (issue 1167):* an ISIN adopted from the source is counted on the ISIN line only, so N counts the other fields, and an ISIN adopted alone leaves no Stammdaten line |
  | Rundung beim Split | `rounding_differences` | "N Abweichung(en)" |
  | ISIN | `choices.identity_choice`, `.isin_changed_on`, `identifiers.source_isin`, `.target_isin`, `identifier_aliases.created` | "<ISIN> bleibt; <ISIN> ist jetzt frühere ISIN", or "<ISIN> übernommen; <ISIN> ist jetzt frühere ISIN · Änderung vom <date>", or "<ISIN> von der Quelle übernommen"; *amended 2026-10-07 (issue 1067):* keyed on the stored ISINs, not the given choice — with an ISIN on both sides the choice's sentence, on the source only "… von der Quelle übernommen", on the target only or on neither no line |
  | Wahl | `choices.collapse_key_equal` | "gleiche Buchungen: als Duplikate entfernt" / "… beide behalten"; absent when there was nothing to choose |
  | Prüfung | `linearity.*` | "Saldo an N Tagen bestätigt" (cash), "Stückzahl an N Tagen für N Wertpapiere bestätigt" (depot), "Stückzahl an N Tagen in N Depots bestätigt" (security) |

  The removed bookings are named per reason because the payload now counts
  them so (`transactions.deleted_by_reason`, beside the unchanged
  `transactions.deleted`), so the agent and the operator read the same
  split.
- **The way in (⑤).** The date in a survivor's "merged from … · <date>"
  line (G13.1 above) and in a security's "merged on <date> from …" basis
  clause (G3-A above) links `/portfolios?merge=<id>#merge-records`. The
  query opens the section and that entry's result **server-side**, because a
  fragment does not reliably open a `<details>`. *Deviation from the board,
  stated:* the board's fragment names the row (`#merge-record-<id>`); the
  build's names the section, because each entry renders twice (the table row
  and the phone row, one of them always `display: none`) and a fragment that
  points at the hidden copy scrolls nowhere. The opened result marks the
  entry; the list is dozens of rows, not thousands. **Closing act γ:** the
  section and every entry carry `scroll-margin-top` (the top bar's height
  plus `--space-3`), so the fragment does not land under the sticky bar, and
  the `MergeFocus` hook focuses the opened entry's visible result summary
  once per opened id, which brings it into view (D8). A link naming a merge
  a cut list does not carry — older than the newest 100 — opens the section
  with a `.hint` under its hint, "The merge the link names is not among the
  newest 100 listed here." (board 02, A8); in a whole list an unknown id
  names no merge and nothing is said. In a security's basis line the clauses
  sit in one inline `span.summary-basis__text`, because that line is a flex
  row and the date link split the sentence into flex items (D5).
- **Under 560 px** the table gives way to `.phone-row`s (UX-DR27):
  "source → target" (600, wrapping) over "date · kind · by" — the phone row
  has no figure for its right edge, because a merge carries no amount, so the
  date moves into the identifier line — and the same result disclosure full
  width beneath. Nothing scrolls sideways.
- **Empty:** the section stays, with one `.empty-state` sentence naming where
  a merge starts — "No merge yet — “Merge into…” is in the row menu of every
  account, depot and security." — and no action, because the list creates
  nothing (the precedent is Realized's "no closed sales" sentence).
- **Read-only.** No kebab, no selection, no button, no form in the section,
  and no wording that suggests a merge can be taken back: there is no unmerge
  (§12), and the confirmation said so before the merge wrote.
- **The `app.css` rules of the pick** (one block after `.merge-stale__changes`):
  ① `.merge-records-table` at `min-width: 0` with nowrap date, kind and
  actor cells; ② `.merge-record__source` muted, `__arrow` ~~subtle~~ muted
  (amended 2026-10-07, issue 1085: it carries the direction) with 3 px
  padding, `__target` accent 600 underlined, `__target--gone` muted 400 not
  underlined, `__target--deleted` italic, `__later` a 12 px muted line whose
  link is the accent; ③ `.merge-manifest` summary at 12 px/500 with the
  chevron top-aligned, `__counts` a two-column grid indented 16 px,
  `__basis` 11.5 px muted; ④ `.merge-records__rows .phone-row` one column and
  the table hidden under 560 px; ⑤ `.merge-date-link`.
- **Stated, not settled here:** security merges appear on a page titled for
  accounts and depots; the board's "Gegen A" accepts that cost, and the
  subtitle is unchanged.

## Amendment 2026-10-01 — Securities detail: releasing manual quotes *(Sprint 17 pick G3-A, Lane V2, T-9)*

Board `mockups/ux-design-2026-10-01/03-quote-release`, variant A (plan D-9,
silence adopts it). Built in `PortfolixirWeb.Securities.ManualQuotes` (the
note and the result's words), `PortfolixirWeb.Securities.QuoteReleaseDialog`
(the dialog) and the Quotes tab of `PortfolixirWeb.SecuritiesLive`. The page's
first quote write; the write is `Quotes.release_manual/4`, unchanged (one
transaction that locks the security, one journal entry whose before-image is
the released rows), run as the operator.

- **The note.** At the head of the Quotes tab, above the range's basis line,
  a `note`-severity data note (UX-DR17: context, nothing is wrong): "7 manual
  quotes in the stored history, from 2026-06-30 to 2026-09-16." — counted over
  the **whole stored history**, not the chart's range (the basis line under it
  says the table is the range), from `Quotes.manual_summary/2`. Where every
  stored quote is manual (a demo dataset, a security without a provider) it
  reads "…; every stored quote is manual."; one manual quote reads "One manual
  quote in the stored history, on <date>." Then "A manual quote has
  precedence: the quote sync leaves it standing until it is released." and
  the remedy, a child of the note: the `.link-button` **Release…** (a word,
  no glyph: none means "release", and lending one a second meaning breaks
  UX-DR16). No manual quote: no note and no control (A7) — an all-clear is
  not a finding. The dates are `<time datetime>` elements (rule ③).
- **The dialog** is a native `<dialog class="modal quote-release-dialog">`
  (the `ModalDialog` hook, no `aria-modal`), titled "Release manual quotes —
  <name>". Top to bottom: the attention note when the quote sync cannot fetch
  the security — no adapter for its provider, or one that cannot ask for it,
  Yahoo without a ticker (`QuoteSync.adapter?/2`, closing act γ D7) — "The
  quote sync fetches no quotes for this security: the released days stay
  without a quote." (A3); the custom range's ISO pair (`.period-range__pair`, From/To,
  prefilled with the first and last manual date, both inclusive, UX-DR19);
  the field error under the pair when one is shown; the chip row
  (`.period-years` with `.filter-chip`, the Wealth popover's year chips):
  "All · N" and one chip per **stretch** — a run of manual quotes with no
  quote of another source between them — "<from> – <to> · n" (a one-day
  stretch "<date> · 1"), the five newest, ascending, a stretch spanning every
  manual quote left to "All" so no range has two pressed chips; a chip fills
  the pair, and the chip equal to the pair is pressed (`aria-pressed`); more
  than five stretches add a `.hint` under the row, "The 5 newest of 7
  stretches; “All” covers every one." (UX-DR26: a cut list says so; γ D3,
  n7); then one `.hint` sentence in the code's words:
  "The manual closes in the range are removed and kept in the journal with
  their values; the provider's quotes in the range stay as they are." plus,
  only where an adapter exists, "The next quote sync stores the provider's
  close for the released days; until then they have no quote."
- **The band foot** (`.modal-footer--band`): Cancel (ghost), the spacer, then
  the confirm, `.button-danger` — danger, because nothing in the UI restores
  a release even though the journal keeps it — naming the count of the
  range: "Release 7 manual quotes", following the pair on every change. One
  confirmation, never a second `data-confirm` — and **only the confirm
  writes** (closing act γ D1): it is a `type="button"` outside the form,
  carrying the pair and the count it shows; Enter in a field submits the
  form, which re-counts and checks the pair (the field errors below) and
  writes nothing. The close button keeps its 30 px beside a title that
  wraps, 44 px under a coarse pointer (UX-DR6, γ D6) — since Sprint 18 the
  rule of every `.icon-button`, not of this dialog (Amendment 2026-10-03,
  the icon button).
- **States.** A valid range with no manual quote: the confirm reads "Release",
  disabled, its reason beside it as text — `.merge-footer__why` "No manual
  quote in the range.", the merge dialog's rule (disabled, never merely
  pale), reused as it stands (A4). A "To" before its "From": on confirm, "The
  end date is before the start date." at the field (`.field-error`,
  `aria-invalid` on To), nothing written, the dialog stays; a field that is
  no date: "Not a date — use YYYY-MM-DD." at that field — the custom range's
  own words (D5, A6). The confirm is not disabled for an unreadable pair:
  the refusal lands on the field that can fix it. **Recounted (A8, γ
  CR-2):** where the range holds another count than the confirm showed — a
  manual close written or released since — nothing is written, the
  `.field-error` slot under the pair (no field marked) says "The range now
  holds 5 manual quotes — check and confirm again.", and the confirm names
  the new count.
- **The result (A5)** is panel-local, beside its trigger rather than in the
  page-level slot: `AppShell.inline_result` `#quotes-release-result` at the
  head of the tab, its regions present before the action, a note: "4 manual
  quotes released, from 2026-06-30 to 2026-07-03." — the count and dates of
  the write's answer (`released`), not of the dialog — then "The next quote
  sync stores the provider's close for these days." ("for this day" for one)
  with **Sync prices** as its follow-up — the Chart tab's words, but since
  Sprint 18 (U5, H7.4, issue 1033) syncing this security only
  (`sync_quotes_released`, `QuoteSync.sync_security/2`), where it once ran the
  catalog's `sync_now` — or, where the sync cannot fetch the security, "The quote sync
  fetches no quotes for this security: these days stay without a quote." and
  no button (γ D7, n6). Where the release took the last manual quote, and with
  it the note's **Release…** that opened the dialog, the focus goes to the
  result's dismiss (`data-focus-fallback` on the dialog, read by the
  `ModalDialog` hook; WCAG 2.4.3, γ D2). It stays until dismissed (its own `dismiss_release_result`), the
  next action on it (Sync prices), or a navigation. Manual quotes left over
  keep the note under it, with the new count. `inline_result` gained an
  optional `follow_up` slot and `dismiss_event` for this; the message may be
  safe markup (the `<time>` dates).
- **The sync's own result** *(Sprint 18 U5, issue 1012, H7.1b)*: where the
  sync kept manual quotes against a provider close for the same day, its
  result adds "3 manual quotes were left standing where the provider
  returned a close." (German "3 manuelle Kurse blieben stehen, wo der
  Anbieter einen Schlusskurs lieferte."; "One manual quote was left
  standing …" for one) — Amendment 2026-10-03, the sync's count.
- **Under 720 px** the dialog is the merge dialog's bottom sheet:
  `.quote-release-dialog` joins the selector lists of the `.merge-dialog`
  phone rules (full width, at most 88 % high, the foot stacked — the reason
  with "↓ ", the confirm on a line of its own, then Cancel — 44 px buttons).
- **The `app.css` rules of the pick:** ① `.quote-release-dialog { max-width:
  460px }` and `.quote-release-form` a grid with `--space-2` gaps; ② the
  phone sheet by joining the merge dialog's 720 px selector lists; ③
  `.data-note__body time { white-space: nowrap }`, so a 390 px line never
  breaks a date inside it. *Amended 2026-10-07 (Sprint 19 U3):* the note's
  dates read `Format.date` — a German one has no hyphen to break at; the
  rule keeps an English ISO date whole.
- **Stated, not settled here:** the remedy link-button is below the 44 px
  coarse-pointer floor, as every `.link-button` remedy in a note is (the
  board's Part 4 finding, filed rather than fixed here; settled by Sprint 18
  U4, Data note → the remedy's touch target). The dialog's title
  interpolates the stored name without `<bdi>` isolation, as the merge
  dialog's does (G12.2-B's named follow-up). Dialog count: one more native

  board's Part 4 finding, filed rather than fixed here). The dialog's title
  isolates the stored name in `<bdi>` since Sprint 18 (H8.8, issue 968), as
  the merge dialogs' do. Dialog count: one more native
  dialog; the lifecycle's record above now reads seventeen `<dialog>`
  elements in `lib/portfolixir_web/`, still with zero `aria-modal`.

## Amendment 2026-10-03 — Wealth → Holdings → Performance: the contribution table *(Sprint 18 PR β F3, ADR-0051 §12 pick A, FR-41)*

Board `mockups/fr41-2026-09-25/01-contribution-surface`, variant A (signed
with ADR-0051 by the merge of the Sprint 17 planning PR; B and C not built).
Built in `PortfolixirWeb.Portfolio.ContributionTable`, placed by
`PortfolixirWeb.PortfolioLive`; the rules are in `app.css` under "The
contribution table under the Wealth performance chart". It is the human view
of the contribution read (`Performance.Contribution.for_view/2`), and it is
**never in the classifications tree** (ADR-0051 §8).

### Placement and scope

- **Inside `#portfolio-performance`, directly under the chart** and its basis
  lines (the date range with "computed", the view's composition label), so
  the badge, the chart and the table share one section head: the series
  toggle, the period control and the custom-range disclosure.
- **The scope is the walk's own:** the page's view across all portfolios
  (Everything when none is picked), the period the control shows, the
  portfolio's base currency. The sum row is therefore the money figure of
  the badge, "+x EUR in the period" (ADR-0051 §3, I1), printed by the
  badge's own rule (a plus before a positive amount, two decimals), so the
  two read the same characters. LiveView tests pin the equality on seven
  worlds: remainder lines and a sold position, more than ten positions, an
  unvalued position, a view, before and after a period change, a booking
  behind the open page, and a view deleted behind it.
- **The two read the same colour, too** (repair R1, board
  `mockups/ux-review-2026-10-03/01-contribution-repairs`): the badge's money
  span carries the sign class of the money figure, not the TTWROR's, so a
  deposit before a fall — a positive return beside a money loss — prints the
  loss in {colors.danger} above the sum row's red, and a zero takes the
  badge's flat {colors.text-muted} (`.perf-badge .is-flat`). The `<p>` keeps
  the TTWROR's class for the percentage.
- **It loads on its own.** The badge re-chains the cached walk; the table
  runs a windowed walk per period (ADR-0051 §5), async, with the block
  skeleton and the "computing" cue (UX-DR20) while it does — a
  `role="status"` region with `aria-busy="true"` (repair R7b). While the badge
  shows a superseded series (ADR-0032 §6) the table keeps its skeleton, so
  its sum never answers a figure the badge no longer shows; a failed walk is
  a `problem` note, "Computation failed. Reload retries.". Holdings only:
  the Allocation tab never computes it.
- **Both answer from one data state.** Each read notes its view, its day
  and the global data version before and after it ran. Once both have
  landed, the one that read older data is read again — a superseded badge
  becomes the labelled stale series, so the table waits on its skeleton —
  and a read a write landed in the middle of is read again too. A booking
  behind the open page, a view deleted in another tab or midnight passing
  therefore never leaves the sum and the badge on two different figures.

### Anatomy, top to bottom

- **The head** (`.contribution__head`): the section's `h3` "Beitrag je
  Position" and, right-aligned on the same row, the scope line in the basis
  voice (12 px, muted): "1J · Ansicht Alles · sortiert nach Beitrag" — the
  page's period label and its existing "Ansicht %{name}" words. Over the
  empty state the line ends after the view: nothing is listed to be sorted
  (repair R7a, board `mockups/ux-review-2026-10-03/01-contribution-repairs`).
- **The table** (`#contribution-table-wrap > table#contribution-table.data-table`,
  labelled by the `h3`): Wertpapier · Anfangswert · Zu-/Abflüsse · Erträge ·
  Kosten · Endwert · Beitrag, the six figures `.num`. A reading table, not a
  matrix (`min-width: 0` on the wrapper's table, the figures `nowrap`, the
  name at least 14ch and wrapping), with UX-DR15's scroller as the fallback.
  The name and its sub-line wrap between words — `overflow-wrap: break-word`
  with `hyphens: auto`, so a browser with the page language's dictionary
  breaks a German compound at a syllable with a hyphen, and one without
  keeps the word whole and widens the column to it. Never `anywhere`, which
  split "Fremdwährungsko|nten" at 561–1024 px (repair R4, board
  `mockups/ux-review-2026-10-03/01-contribution-repairs`).
- **A position row**, largest contribution first (the payload's order): the
  name; under it, in 12 px muted, the payload's two flags in words where a
  position was not held at both ends — "zu Beginn nicht im Bestand", "am
  Ende nicht mehr im Bestand", "weder zu Beginn noch am Ende im Bestand" (a
  position sold inside the period is a row; so is one with income held at
  neither end). Anfangswert, Kosten and Endwert unsigned; Zu-/Abflüsse and
  Erträge signed and **uncoloured** — a flow's sign is a direction, not a
  gain. The Beitrag signed in its sign colour (`span.is-positive` /
  `.is-negative`, zero uncoloured), with the **drift bar under it**:
  `.drift-bar` at 110 px, block, right-aligned under the figure (`margin: 5px
  0 0 auto`), the fill right of the zero line in {colors.positive} for a
  gain and left in {colors.danger} for a loss, scaled so the largest
  absolute contribution fills 45 % of the track (Drift bars, issue 798). A
  zero contribution keeps the track with no fill. Decorative and
  `aria-hidden`: the figure carries sign and colour (UX-DR7).
- **The unvalued marker** (UX-DR25): a row that counted zero on some days
  carries `.contribution-unvalued-mark` after its name — "240 Tage null", 11
  px/600 in {colors.warning} inside a dashed {colors.warning} pill. The word
  is the channel; the colour is the third. *Amended 2026-10-31 (#928, the
  α closing act's UAT):* in words, „240 Tage mit 0 bewertet“ (English "240
  days at zero"), since „null“ read as a programming null; every „N Tage
  null“ below reads so. *Since #1055 (Sprint 19 PR α M3,
  board `mockups/ux-design-2026-10-04/02-money-notes`, pick J2 A):* the
  "Währungseffekt auf Bargeld" line carries the same marker, as built, once
  per cash account that counted zero in the period, with the account's name
  before its days — "Tagesgeld CHF: 18 Tage null" — because the line holds
  the jump the account's first rate brings, and the line itself is not the
  account. The other two lines never carry one.
- **More than ten positions:** the ten largest **by absolute amount**, in
  the table's order, then a row (`td[colspan=7]`, muted) "20 kleinere
  Positionen sind ausgeblendet; die Summe enthält sie." and the
  `.link-button` "Alle 30 anzeigen" (`aria-expanded`), which opens every row
  and then reads "Nur die zehn größten anzeigen". Pure presentation — nothing
  recomputes — and the choice survives a period switch. The sum row always
  covers every position.
- **The remainder** under its own head row, "Keiner Position zugeordnet" (11
  px/700 uppercase, letter-spaced, muted, on {colors.bg-muted}); its three
  lines on the same band, each with a 12 px muted sub-line and "—" in the
  five position columns, the figure signed in its colour. The band is one
  rule over the four rows that outranks the zebra stripe and the row hover
  (0,3,3 against 0,2,3), so it stays solid however many positions sit above
  it (repair R2, board `mockups/ux-review-2026-10-03/01-contribution-repairs`):
  - **Zinsen** — "Zinsbuchungen ohne Wertpapier: Kontozinsen und Kupons, die
    ohne ihre Anleihe gebucht sind" (desktop only; the phone's remainder row
    has no note). *Amended 2026-10-31 (issue 928, board
    `mockups/ux-design-2026-10-09/09-money-states` ④, before/after; ADR-0051's
    amendment of 2026-10-09):* a coupon that names its bond is that
    position's income, in its Erträge and its Beitrag, and leaves this line;
    the line holds the interest naming no security, which the note now
    says. It names no release date: a coupon written without its bond after
    the change lands here too. The note runs to two lines at 980 px (the
    line 65 px tall); at 390 px the bond's line gains "· Erträge 400,00" and
    the remainder row fits on one line. Was: "Konto und Kupons; eine
    Zinsbuchung trägt kein Wertpapier";
  - **Einzelne Gebühren und Steuern** — "Ohne Handelsbezug, auch mit
    Wertpapier";
  - **Währungseffekt auf Bargeld** — "Fremdwährungskonten und
    Abrechnungsdifferenzen von Käufen und Verkäufen": the engine puts a
    trade's settlement difference between its cash and its security leg in
    this line (ADR-0051 §3), and the sub-line says so rather than leaving
    "Bargeld" to suggest balances only.

  English: "Not attributed to a position"; "Interest" — "Interest bookings
  that name no security: account interest, and coupons stored without their
  bond" (was "Account interest and coupons; an interest booking carries no
  security"); "Standalone fees
  and taxes" — "Not part of a trade, even when one names a security";
  "Currency effect on cash" — "Foreign-currency balances and the settlement
  differences of buys and sells". All three lines always render, a zero
  included: the anatomy does not change with the data.
- **The sum row** "Summe = Ergebnis im Zeitraum", 700 under a 2 px
  {colors.border-strong} rule: Anfangswert, Zu-/Abflüsse, Erträge, Kosten
  and Endwert summed over **all** positions; the Beitrag is the period's
  result (`totals.result`, the figure the badge's walk computes), which the
  positions and the three lines add up to (I1), signed in its colour with
  the currency as `.value-suffix`.
- **The basis line** (`p.summary-basis`, 12 px muted, UX-DR11), the board's
  four sentences in the house's dot-separated basis voice: "Beitrag =
  Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten · je Position in
  EUR, einschließlich der Währungsbewegung · Anfangswert: der Schluss des
  Vortags · Positionen und Restposten ergeben genau das Ergebnis im
  Zeitraum; Einzahlungen und Entnahmen sind kein Ergebnis".
- **The unvalued note** (UX-DR25 clauses 1 and 3), last: one `attention`
  data note with the count and every name in bold, each with its days and
  reason — "3 Positionen zählten an einigen Tagen des Zeitraums null:
  **Saltmarsh Logistics SE** (240 Tage, kein Kurs gespeichert), … Sie bleiben
  in der Summe, so wie im Ergebnis darüber." No remedy control: nothing here
  can supply a past price or rate.
- **The account sentence** *(#1055, pick J2 A)*: a cash account in a foreign
  currency that held money and counted zero on some days of the period, for
  want of a rate, is named in the same note, after the positions and in
  their shape — "Ein Verrechnungskonto zählte an einigen Tagen des
  Zeitraums null: **Tagesgeld CHF** (2.000,00 CHF, 18 Tage, kein
  Wechselkurs gespeichert)." The balance is the account's own, in its
  currency (UX-DR25 clause 2), never a converted one: there was no rate to
  convert with; it prints at least two decimals and every further digit it
  carries. The days include the day before the period, whose close is the
  start value: a period that opens on the first rate's day holds the whole
  jump, so it names the account. When the currency's first exchange rate
  arrived inside the period while the account still held money at zero, a
  second sentence says where the balance went: "Mit dem ersten Wechselkurs
  am 01.08.2026 kam sein ganzer Saldo in den „Währungseffekt auf Bargeld“ —
  das ist kein Währungsgewinn." — "kein Währungsverlust" for an overdraft,
  "weder ein Währungsgewinn noch ein Währungsverlust" for balances of both
  signs. "Wechselkurs", never "Kurs", which the screen keeps for a
  security's price. *Extended 2026-10-31 (issue 1150, board
  `mockups/ux-design-2026-10-09/04-wealth-income` ⑤, German copy):* the rule
  holds for the backfill control (`fx_backfill_control/1`) — "Die tägliche
  Synchronisation der Wechselkurse kann …", "Historische Wechselkurse
  nachladen", "Nachladen hat 214 Wechselkurse gespeichert." — and for the
  Flows and Costs facets' notes ("kein gespeicherter Wechselkurs") and ⓘ
  ("zum Wechselkurs …", "kein Wechselkurs gespeichert", "zum Wechselkurs
  eines Nachbartags"), and for the Trades tab's remedy, which quotes the
  button; since the review of the γ4 build also for the Income facet's ⓘ
  ("zum letzten gespeicherten Wechselkurs …", "ohne solchen Wechselkurs")
  and the hint that no security-currency cost is derivable ("kein
  gespeicherter Wechselkurs am Buchungstag"). An account emptied before its rate came gets the first
  sentence only: nothing entered the line. An account still at zero on the
  period's last day reads "Ein Verrechnungskonto zählt bis zum Ende des
  Zeitraums null: **…** (…)." (board J2 A, pin a2), after the others.
  Several accounts take the plural ("2 Verrechnungskonten zählten …", "…
  zählen bis zum Ende des Zeitraums null"), and the second sentence names
  each account whose rate came, with its date ("Mit ihren ersten
  Wechselkursen kamen die ganzen Salden von Tagesgeld CHF (01.08.2026), …
  in den „Währungseffekt auf Bargeld“ — …"). One finding, one note
  (UX-DR17): with no position at zero the note carries the accounts alone,
  and an empty window that still held such an account shows the note under
  the empty-state sentence. The note follows the period: switch to a period
  after the first rate and the account leaves it with the jump. No sync
  control (clause 3): a rate synced today cannot value a past day.
- **The empty window** (ADR-0051 §4): no walked day in the period, or nothing
  held and no remainder line moved — the `.empty-state` sentence "In diesem
  Zeitraum gibt es nichts aufzuschlüsseln: Keine Position war im Bestand, und
  weder Zinsen noch Gebühren noch Währungseffekte fielen an." No table, no
  sum row, never a table of zeros.

### Under 560 px *(UX-DR27)*

`#contribution-table-wrap` joins the phone lists' 560 px block and
`ul#contribution-phone-rows.phone-rows` shows: the transactions shape, two
children (body and figures), no logo, no kebab, no bar.

*Amended 2026-11-05 (Sprint 24 P1, #1366 line 2, the owner's report of
2026-11-04; board `mockups/ux-design-2026-11-05-sprint24-p1`, before/after):*
the rows take over where the table's columns stop fitting, not under a
560 px viewport. `#performance-contribution` is a size container
(`container: contribution / inline-size`), and `@container contribution
(width < 820px)` hides the table's wrapper and shows the rows; the
wrapper left the phone lists' 560 px block. Measured on the review seed:
the German table needs 814 px of columns (the English one 753 px) and the
wrapper's 2 px border, the same in every period and with every row shown;
before, it scrolled sideways with „Beitrag“ out of view from a 1090 px
window with the sidebar open down to 900 px, and from 856 px to 561 px
without it. Like the accounts card (issue 1145), the query reads the
block's own width, so the sidebar's 220, 72 or 0 px never decides it; a
figure longer than the seed's still has UX-DR15's scroller above the
bound. The heading below keeps its name; the rows are the same.

- **A position:** the name (600, wrapping) over "Anfang → Ende" — or, not
  held at both ends, the held words — then "Zufluss in die Position x" /
  "Abfluss aus der Position x" (#1090), "Erträge x" and "Kosten x" where not
  zero and the "N Tage null" marker; on the right the Beitrag (14 px/600,
  sign colour). *Amended 2026-10-31 (issue 1123, board
  `mockups/ux-design-2026-10-09/04-wealth-income` ②, before/after):* the
  costs clause follows the basis line's order (flows, income, costs) and
  prints the desktop "Kosten" column's figure, unsigned, so "zu Beginn nicht
  im Bestand · Zufluss in die Position 920,00 · Kosten 10,00" over "+32,50"
  reconciles. The remainder row's "Gebühren/Steuern" is unchanged.
- **"N kleinere Positionen …"** and the same control, as a row of its own.
- **The remainder** as one row on the {colors.bg-muted} band: "Keiner
  Position zugeordnet" over "Zinsen +x · Gebühren/Steuern −y · Währung +z",
  then "· Tagesgeld CHF: 18 Tage null" per account that counted zero
  (#1055), as a position row carries its "N Tage null", the remainder's
  total on the right. The band bleeds `--space-2` into the
  list's gutter on both sides (`margin-inline: calc(-1 * var(--space-2))`)
  and is padded by the same amount, so its name starts and its figure ends
  on the same edges as every other row's and the figures stay one
  right-aligned column (repair R5, board
  `mockups/ux-review-2026-10-03/01-contribution-repairs`; padded inside the
  list, it had moved both 8 px in).
- **The sum** under the 2 px rule: "Summe = Ergebnis im Zeitraum" (700) over
  "Positionen und Restposten", the total with its currency suffix (700).
- The head, the basis line and the note stay as they are, wrapping.

### Kept apart from the board, and why

- **Held words, not "verkauft 2026-04-17" / "gekauft 2026-01-12".** The
  payload carries `held_at_start` and `held_at_end`, not the dates, and a
  position can arrive by delivery or leave by transfer: the words stay true
  for every way in and out.
- **The basis line** keeps the board's content in the basis voice instead of
  four sentences (UX-DR11), and the scope line reuses the page's existing
  "Ansicht %{name}" words (no colon).
- **The phone rows** carry no avatar: the board's initials were the mock
  frame's stand-in for the securities list's logo, and the remainder and sum
  rows would need glyph avatars of their own. The rows follow the trades
  rows instead. The sum row's second line names what it adds up rather than
  "= Abzeichen oben".
- **The unvalued note** names each position with its own days and reason,
  because several positions can count zero for different reasons; the board
  drew one.
- **Signs** are the house formats (`Format`): a hyphen-minus, not the
  board's typographic minus, as the badge prints them.
- **The "show all" control**, which the board named but did not draw, is a
  table row between the positions and the remainder, where the hidden rows
  would appear.

### Stated, not settled here

- The show-all control is a standalone `.link-button` and takes the
  treatment a rule's name on Risk has (`.policy-rule__name`), through its
  own class `.contribution-show-all`: 44 px high under a coarse pointer
  (UX-DR6) and the 2 px {colors.accent} ring at a 2 px offset on
  `:focus-visible`, in the table's row and in the phone row alike (repair
  R3, board `mockups/ux-review-2026-10-03/01-contribution-repairs`). Scoped
  to this control: a remedy link inside a note's sentence keeps its own
  finding and its own remedy, because growing its line would reflow the
  sentence.
- ~~A security stored twice under one name (a duplicate awaiting a merge)
  reads as two rows with the same name; the ISIN is in the payload but not
  on the row.~~ **Settled 2026-10-07 (issue 1057, Sprint 19 PR γ U4, pick
  J6.2 A):** each twin carries the identifier that tells it apart, the ISIN
  else the number, after its name in the table and in the phone row — see
  Components → Twin names.

## Amendment 2026-10-03 — Tables: five conformance repairs *(Sprint 18 pick H4; issues 1009, 1010, 913, 911, 1011)*

Board `mockups/ux-design-2026-10-02/04-tables-conformance`, "after", and
**A** for the positions worklist (plan D-8, adopted by the planning PR's
merge). The spec already fixed every answer but one; this records how each
repair is built, so the next reader holds the screen against words that
match it.

### The subject column sticks to its scroller *(issue 1009, rule ①)*

- **The scroller is the sticky container.** `.data-table-wrapper > table`
  sets `overflow: visible`, beside its `min-width: max-content`: the global
  `table { overflow: hidden }` (and, under 560 px, `overflow-x: auto`) made
  every table its own scroll container, and a table exactly as wide as its
  content never moves, so `.col-subject` stuck nowhere. A bare table outside
  a wrapper keeps the global fallback. Measured on the board: the
  realized matrix's "Gesamt" ended 87 px outside its scroller at 1200 px and
  677 px outside at 390 px; after, it stands flush with the scroller's edge
  and the months scroll beneath it.
- **Three companion rules ship with it**, because a column that really
  sticks shows what an inert one hid:
  - **①b the seam is an inset shadow** (`.col-subject { border-left: 0;
    box-shadow: inset 1px 0 0 {colors.border} }`): a collapsed table (the
    drift tables) paints a cell's border itself and leaves it behind when
    the cell sticks;
  - **①c the pinned head cell keeps the head row's grey** (`thead
    .col-subject { background: {colors.bg-muted} }`); `.data-table thead
    th` outranks it and keeps its own head colour;
  - **①d the pinned cell is opaque on striped and hovered rows**: the
    stripe is 24 % {colors.bg-muted} over transparent, so on
    `.data-table` an even row's pinned cell takes the same 24 % over
    {colors.bg-elevated}, and the hover rule comes after it.
- **①d reaches the history** (the closing act's finding; board
  `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G5), which the
  board's stated doubts had first left: `#transaction-list` is no
  `.data-table`, its hover is the global `tbody tr:hover` wash on the `tr`
  (42 % {colors.accent-soft} over transparent), and the wash stopped at the
  opaque pinned Balance of an account-filtered history.
  `#transaction-list tbody tr:hover td.col-subject` gives the cell the same
  42 % over {colors.bg-elevated}: it follows the wash and stays opaque.
  Under 560 px the history is two-line rows with no pinned column.
- **Kept, as the board's stated doubts left them:** the wrapper, not the
  table, now clips a header popover; the tree's Drift ⓘ opens over the rows
  as before.

### Sign colour holds in every data table *(issue 1010, rule ②)*

- **One general rule:** `.data-table td.is-positive` / `.is-negative`
  (specificity 0,2,1) outrank `.data-table tbody td { color }` (0,1,2), so
  every signed cell of a data table carries its sign colour — the
  security's open lots, closed trades and holdings, the Cash-flow trades.
  The colour rule of Colors ("wherever a sign exists, at every level of a
  table") is now true of the build.
- **A muted drift row keeps a red loss:** `.drift-table tr.is-muted
  td.is-negative` (0,3,2) outranks the row's grey, so a position row's
  negative drift is red while its name stays muted.
- **The table-scoped copies are gone, pixel-identical:** Sprint 17's
  `#realized-trades-table td.is-positive / .is-negative` (board 01 rule ⑥)
  and pick H1's `#detail-closed-trades-table` pair. Their muted-dash lines
  stay: a muted class in a cell is outranked the same way, but it is not a
  sign, and a general muted rule is outside this issue. *Amended 2026-10-08
  (issue 1142, Sprint 20 board 02 rule ②):* that general rule exists now,
  `.data-table td.trade-pa--na`, and the two muted-dash lines are gone with
  it.
- A `<span>` carrying a sign class inside a cell was never affected.

### The split ratio and the Balance join the `.num` family *(issue 913, rule ③)*

- **Markup only, no CSS:** the history's split-ratio cell
  (`td[data-role="split-ratio"]`) carries `num`, which `#transaction-list
  td.num` already right-aligns in tabular figures, so "2:1" stands in the
  Quantity column's alignment instead of at its left edge.
- **The Balance column, found while drawing:** its header carried only
  `col-subject` and its cells `numeric`, a class no rule backs, so header
  and figures sat left. Both now carry `num col-subject`.
- **Under 560 px nothing changes:** the table gives way to the two-line
  phone rows (UX-DR27), where the ratio and the balance already sit right in
  the figures column.

### One basis voice, one disclosure summary *(issue 1011, rule ⑤)*

Three halves, and all three change the picture:

- **⑤a the basis voice has a context-free rule:** `.summary-basis { margin:
  0; font-size: 12px; color: {colors.text-muted} }`, placed before every
  scoped basis rule. Nineteen basis lines rendered as body text (13 px, text
  colour, a paragraph's margins) — the four Cash-flow facets, Risk ×2, Tax
  ×3, Views and Buckets ×3, Snapshots, the Quotes tab, the KPI strip,
  Classifications, the allocation (issue 911's basis line) and the two
  "since" notes. The scoped rules with their own layout keep it:
  `.detail-tab-panel--overview .summary-basis` stays a flex row, and the
  later single-class `.kpi-strip__basis` and `.tree-basis` keep their own
  margins by source order — they gain the 12 px muted voice for the first
  time.
- **⑤b one `.disclosure-summary`, at the spec's control label:** the class
  was defined twice, and the second definition (0.85rem / 600) won, so every
  quiet disclosure summary read at 13.6 px / 600 instead of
  {typography.control-label} (12 px / 500 / 0.04em). The second definition
  is gone and the first carries weight 500 — **not** pixel-identical,
  because the identical picture would have kept the violation. Every
  summary of the class changes, 26 in 16 modules counted with ⑤c's: "Daten
  als Tabelle", the Cash-flow matrices, the merge records, the import, Tax,
  Risk, the dialogs. `.merge-manifest > .disclosure-summary` loses its now redundant
  local 12 px / 500; `.dup-group`'s local 12.5 px stays its own decision.
  **"Neuer Snapshot" joined them at the closing act** (board
  `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G4): its summary
  carried the class and the chevron, but `.snapshot-create > summary`
  (0,1,1: accent colour, weight 600) outranked `.disclosure-summary`
  (0,1,0), so it read 12 px / 600 in the accent and never took the hover's
  text colour. The local rule is gone, and with it the summary's entry in
  the ADR-0027 coarse-pointer list, which the class's own 44 px floor
  covers; `.snapshot-create` keeps only its margin.
- **⑤c the compatibility records' summary is a `.disclosure-summary`** with
  the 12 px chevron (Accounts & depots, "Portfoliodatensätze
  (Kompatibilität)"), where it was a bare `<summary>` with the browser's
  triangle (UX-DR19); `details[open] > .disclosure-summary
  .disclosure-chevron` turns it.

### Allocation → Positions *(issue 911, section ④; pick **A**)*

- **(a) The hint moves into the Drift cell** (variant A, recommended and
  adopted): the worklist's subject spans what were two columns, Drift and
  Hint, and `right: 0` can hold only one. The Drift head now carries
  `col-subject`; each Drift cell shows the figure with the hint beneath it
  (`.rebalance-hint`, unchanged), which is the anatomy the tree's position
  rows already have. The "Hinweis" head and the "—" of a row without a hint
  are gone; sorting is still by Drift. Rows get taller by the hint's line.
  Measured on the board at 390 px: 186 px stay for the name, more than the
  144 px name column. Variant B (pin both columns with a coupled
  `right: 10.5rem`) was not taken: a wider quantity widens the Hint column
  and the Drift cell then covers it.
- **(b) The basis line** (`p.summary-basis.allocation-basis`) takes the
  basis voice through the context-free rule of ⑤a: 12 px, muted, no
  paragraph margins.
- **(c) The tree's Drift ⓘ names the portion.** While the payload's
  `drift_basis` is `allocated_portion` (ADR-0040 §2), the ⓘ's sentence gains
  a second one (`data-role="drift-basis-tip"`), the board's draft: "Der Plan
  verteilt 85,0%: Jedes Soll wird vor dem Vergleich auf diesen Anteil
  hochgerechnet, 34,0% zählen als 40,0%. Der unverteilte Rest erscheint
  nicht als Abweichung."
  The worked figure is the first top-level category the plan steers, its
  target divided by the allocated sum — the same division the drift takes;
  a plan with no such category gets the sentence without the figure. A full
  plan, or one over 100 %, measures against the full plan and shows no
  second sentence. Percentages glue their sign, as everywhere in the app.
- **(c′) The ⓘ wraps at phone width** (issue 1053, the closing act's
  finding; board `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`,
  G2). Under 560 px the phone block's `table { white-space: nowrap }` was
  inherited by the ⓘ in the table's head, so its sentence ran on one line
  out of its 18 rem box (measured `scrollWidth` 2196 px in a 288 px box with
  (c)'s second sentence). `.metric-tooltip p` now sets `white-space:
  normal` itself — on the class, at every width, so any ⓘ inside a table
  cell is a wrapping paragraph; where nothing set `nowrap` the picture is
  identical. Seen while drawing and left for its own change: inside a
  numeric head cell (`th.num`) the paragraph also inherits `text-align:
  right`, at every width.

## Amendment 2026-10-03 — Coral passes light-mode contrast *(Sprint 18 pick H5, issue 908)*

Board `mockups/ux-design-2026-10-02/05-light-contrast`, "after" (before/after,
no variant). Link text is the accent colour at body size, at rest, plus an
underline (G7-A): `.link-button` (and `.policy-rule__name`),
`.merge-date-link`, `.merge-record__target`, `.kpi-summary__link`; accent
text on the accent tint is the same case (`.alert-success`, the active
navigation). Violet and teal cleared 4.5:1 on every light surface; **coral
did not** — 4.38 on the canvas, 4.15 in a note's muted well, 3.91 on its own
tint and in a problem note — so with the coral accent picked, every link
was body-size text the spec itself barred.

- **One token, two lines:** `--color-accent-coral` goes from `#e11d48` to
  `#ce1b42` in `:root` and in `[data-theme="light"]`, the two places light
  mode sets it. Same hue (HSL 347°, saturation 77 %), lightness 49.8 % →
  45.7 %: the smallest step that clears 4.5:1 on all six light surfaces; the
  binding one is coral-soft, which is also {colors.danger-soft}, at 4.53. The
  dark blocks keep `#fb7185` and measure as before. `--brand-coral-2` (the
  logo gradient) keeps `#e11d48`. The documentation site's stylesheet
  (`docs/styles.css`) shares the accent palette and takes the same light
  value.
- **What moves with it:** the coral fills (`.button-primary`, the active
  segment; white labels on them 4.70 → 5.44), the accent picker's coral
  swatch, the accent dot, the SMA-200 line and the second benchmark
  overlay — all slightly darker, all with more contrast. The operator sees
  this.
- **Not taken:** `#be123c` (rose-700, the step teal uses) leaves more margin
  (5.24 on coral-soft) but changes the look more; a separate `--color-link`
  token would leave the fills and chart lines alone but needs a token in
  five blocks and a sweep of every rule that colours text with the accent,
  and would still miss `.alert-success` and the active navigation.
- **Pinned by tests:** `CssAccentContrastTest` computes every accent's
  ratio from the token values in `app.css` (WCAG 2.x relative luminance,
  translucent tints composited in sRGB over the panel colour) on the six
  light surfaces and the white label, and on the three dark surfaces and the
  accent's own dark tint, and fails below 4.5:1; the decided value itself is
  pinned beside the other decided tokens in `CssThemeTokenParityTest`.

## Amendment 2026-10-03 — Touch targets and focus *(Sprint 18 pick H6, U4; issues 1013 and 1033)*

Board `mockups/ux-design-2026-10-02/06-touch-focus`, "after" and pick
H6.1 = A (plan D-8, silence adopts the recommendations). Each rule is in
`app.css` beside the class it repairs; `test/invariants/css_touch_and_focus_test.exs`
pins them.

### The icon button *(H6.2 and H6.2b, rule ②, on the class)*

`.icon-button` is the 30 × 30 square it declares at every call site: the
class sets `min-height: 0`, because the base `button { min-height: 34px }`
made every `<button>` of the class 30 × 34 while every `<a>` of it stayed
30 × 30 (the detail head showed both side by side). It is `flex: none`, so
a close button beside a title that wraps keeps its width. Under
`pointer: coarse` the class takes `min-width: 44px; min-height: 44px` —
**on the class, not per dialog**, as the Sprint 18 plan decided (U4):
UX-DR6's call-site table lists `.icon-button` itself as uncovered, and its
amendment 1 binds the floor to every call site of a class. So the floor
reaches every dialog's ×, the filter sheets, the booking drawer, and every
toolbar icon: Securities' New, Sync prices and Columns, the detail head's
Maximize and Close, Classifications' New, the import's "copy warnings" and
the column picker's ×. On touch a toolbar grows by 8 px (44 against the
search field's 36); board 06 H6.2b draws it. `.modal-head` and
`.filter-sheet__head` carry `gap: {spacing.2}` between the title and the ×.
The release dialog's three head rules (closing act γ D6) and the detail
head's ID rule for its two buttons are gone: the class covers them.

### The remedy inside a data note *(H6.1, pick A, rule ①; issue 1013)*

Under `pointer: coarse`, `.data-note__body .link-button` takes
`padding-block: 13px; margin-block: -13px` — (44 − 18) / 2 — so its hit
area is 44 px tall while its line stays the note's 18 px and no note
reflows; picture at rest identical (Components → Data note). It grows in the
block direction only, so beside the inline result's dismiss, the other
44 px target in the release result, the two never overlap. Eight call
sites in five kinds of note take it: the manual-quotes note's "Release…",
the release result's "Sync prices", the invisible-characters notes' remedies
(the head's "Edit master data", the research log's two "Append an entry
that supersedes #n"), and the three Tax notes. One remedy outside a note
takes it as a second selector, scoped to itself: the bond block's "Enter
bond data…" (`.bond-strip .detail-tab-empty .link-button`), which stands in
its sentence the same way on a 13 px line of the same 18 px (closing act on
U7, finding 5; board `ux-review-2026-10-03/04-bond-repairs` B4, measured
18.2 px before and 44.2 px after). Not covered, and left as a
follow-up: a remedy written as an `<a>` inside a note (the Overview's
data-quality links) — issue 1013 names the button. Under a coarse pointer
the keyboard focus ring of a remedy wraps the 44 px box; `.link-button` has
no `:focus-visible` rule of its own (the pass's Scope Lock). *Amended
2026-11-01 (the γ closing act, A-F6):* it has one now, shared with every
link inside a data note and the search field (`.link-button:focus-visible,
.data-note a:focus-visible, .search-field:focus-within`): the 2 px accent
ring at a 2 px offset, so no link-button or note link falls back to the
browser's `auto 1px`. The delete's
remedies join the rule (U1's closing act R9, Amendment "Deleting a
booking" below): `.form-help .link-button` (the notes-only drawer's
"Löschen…") and `.alert-warning .link-button` / `.alert-error .link-button`
(Record split's "Gebuchten Split löschen…") take the same coarse padding
and, those three, the 2 px accent `:focus-visible` ring.

### The attention row's focus ring *(H6.3, rule ③; issue 1033)*

`.attention-item:focus-visible` draws `outline: 2px solid {colors.accent};
outline-offset: 2px` with `{rounded.sm}` corners — the ring the KPI strip
directly above already draws, where Chromium's 1 px `outline: auto` was
nearly invisible in the dark theme. One rule for the three Overview cards
that share the class ("Abgeschlossene Trades", "Ziel-Abweichungen",
"Fällig"); the list's 6 px row gap keeps the ring clear of the next row.
Front matter: `needs-attention-card.focus`.

### The inline result's dismiss *(H6.4, rule ④; issue 1033)*

The cause was the base button's 34 px floor, not the 1.4rem the issue
named: `.inline-result__dismiss` declared `height: 1.4rem`, `button
{ min-height: 34px }` won, and the × became a 22 × 34 box middle-aligned on
its line, so a one-line result ("Kurse aktualisiert.") measured 52 px
instead of 36 and its severity word sat 8 px above the sentence. The dismiss
now sets `min-height: 0; height: 1rem` (width, margin and hover unchanged).
Under `pointer: coarse` it is `width: 44px; height: 44px; padding-block:
14px; margin-block: -14px` — a 44 px target whose line stays 18 px; without
that half the floor's removal would have shrunk the touch target to 16 px.
In the release result it stands beside the remedy "Sync prices", both 44 px
tall and grown only vertically, so they do not overlap. Front matter:
`inline-result.dismiss`.

## Amendment 2026-10-03 — The phone at 390 px *(Sprint 18 pick H7, U5; issues 1012, 1033, 909 and 1050)*

Board `mockups/ux-design-2026-10-02/07-phone-390`, "after" and picks
H7.1 = A and H7.5 = A (plan D-8, silence adopts the recommendations); the
security Overview's figures are board `03-bond-master-data`'s rule ④. The
CSS rules are pinned in `test/invariants/css_layout_sweep_test.exs`.

### The quote phone row *(H7.1, pick A, rule ①; issue 1012)*

Under 560 px the Quotes tab's table wrapper (`#quotes-table-wrapper`) joins
the phone lists' hidden wrappers and `ul#quote-phone-rows.phone-rows`
(labelled "Quotes") shows one two-line row per quote of the range, in the
table's order: the date (`Format.date` since 2026-10-07, Sprint 19 U3;
ISO only in English; `.phone-row__name`) over the source badge
(`.phone-row__ids .badge.quote-source`) — the only per-row mark of a manual
close, which sat off-screen in the table's own scroller — and on the right
the close with the security's currency (`.phone-row__figure`), over
"stored <value>" (`.phone-row__figure2`) only where a split adjusted the
close, because elsewhere it would repeat the same number. Two tracks,
`minmax(0, 1fr) auto`, as the trades rows: no logo, no kebab. A row is
61 px against the table's 34. **No cap** on the rows (the board's stated
doubt, UX-DR26): the rows are the table rendered a second time, as every
phone list is, and the table itself carries the whole range; capping the
phone alone would make it say less than the desktop without a stated reason
of its own. "Max" on a long history renders accordingly.

**The basis line follows the layout** (the closing act's finding; board
`mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G6). The price-basis
line (`data-role="quotes-basis"`) said "Die Spalte Gespeichert zeigt die
unveränderten Werte." above rows that have no such column. It now carries
two spans: `.quotes-basis__table`, the table's sentence, and
`.quotes-basis__rows`, the rows' — "Kursbasis: … Wo ein Split einen Kurs
angepasst hat, zeigt „gespeichert“ darunter den unveränderten Wert." The
rows' span is out of the layout above 560 px; the phone lists' 560 px block
swaps the two as it swaps the table for the rows, so a screen reader reads
the one on screen.

### The sync's count of the manual quotes that stayed *(H7.1b; issue 1012)*

The quote sync keeps a manual quote wherever the provider returns a close
for the same day (`Quotes.upsert_many(…, protect_manual: true)`) and counts
it per security as `skipped_manual`. The page-level result
(`#securities-action-result`) now says so after either form of its first
sentence ("Kurse aktualisiert." or "Kurssync abgeschlossen: …"), summed over
every security the sync touched, through `ngettext`: "2 manuelle Kurse
blieben stehen, wo der Anbieter einen Schlusskurs lieferte." / "Ein
manueller Kurs blieb stehen, …". The verb repeats the Quotes tab's note
("lässt ihn stehen"); "übersprungen" stays reserved for a security the sync
does not query at all; the clause names what is counted — collisions, not
every manual quote, which the note counts. With none the result is the
first sentence alone. The OS notification carries the same text. Naming the
securities that kept them is possible from the per-security results and not
proposed.

### The release result's sync, and the single sync's reasons *(H7.4, code only; issue 1033)*

The release result's **Sync prices** (`data-role="release-sync"`) sends
`sync_quotes_released`: it syncs the selected security with
`QuoteSync.sync_security/2`, the row menu's path, where it ran the whole
catalog through `sync_now`. It clears the release result, as its next
action, and its own answer lands in the page-level `#securities-action-result`
— "Kurse aktualisiert." about this one security, with H7.1b's count of the
manual quotes that stayed. The toolbar's and the Chart tab's sync keep
`sync_now`: they mean every security. The single path's answer no longer
prints an atom where it skipped the security: "Kurssync übersprungen: Für
dieses Wertpapier gibt es keinen Kursanbieter." (`:no_provider_adapter`),
"… Der Kursanbieter braucht den Ticker des Wertpapiers."
(`:missing_ticker`), "… Das Wertpapier hat keine Währung."
(`:missing_currency`), "… Eine Kursaktualisierung dieses Wertpapiers läuft
bereits." (`:sync_in_progress`, the single-flight lock). A provider's own
error is printed as it answered. Whether the follow-up's result belongs in
the tab, beside its trigger, stays open; it lands where every sync result
lands.

**A catalog sync that is already running** *(security review 2026-10-12,
H39; board `mockups/ux-design-2026-10-27/07-copy-sheet`)*: one catalog sync
runs at a time across the instance. "Kurse aktualisieren" pressed while the
scheduled sync or another window's runs answers in the same
`#securities-action-result`, as a note (nothing is wrong, nothing is lost):
"Eine Kursaktualisierung aller Wertpapiere läuft bereits; sie wurde nicht
ein zweites Mal gestartet." (English "A price sync of every security is
already running; it was not started a second time."). On the page whose own
sync runs, the busy button stays the answer: the server refuses the pushed
event and says nothing new. "Logo-Suche für alle wiederholen" is a
no-op once queued, keeping its result.

### The detail's range labels *(H7.3; issue 1033)*

The Chart tab's range buttons printed the raw codes ("1M 3M 6M YTD 1Y 3Y 5Y
MAX") and the Quotes tab's basis line interpolated the same code, so a German
reader saw "Zeitraum 1Y" on every first visit while Wealth and the Overview's
KPI strip said "1J". One label function now serves both — German
"1M 3M 6M YTD 1J 3J 5J Max", English "…1Y 3Y 5Y Max"; "MAX" becomes "Max"
in both languages, the one casing EXPERIENCE.md → Period control changes.
`phx-value-range` and the URL keep the code; "1M", "3M" and "6M" are new
msgids that read the same in German; the fallback "Standard" stays. The
Overview's one-year figure label, a literal "1Y" in the template that this
part first left, goes through the same function since the closing act
(board `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G3): "1J"
on the German Overview, as on the chart and the Quotes tab.

### The selected detail tab is in view on arrival *(H7.2, rule ②; issue 1033)*

The detail pane's nine tabs (about 760 px) overflow a phone's row, and the
selected tab is in the URL, so a reload, back or forward, a shared link,
the trades links (`?tab=trades`), Wealth (`?tab=transactions`) or the
Overview's "Fällig" rows (`?tab=events`) arrived on a row resting at
`scrollLeft: 0`: "Kurse" half under the right fade, "Termine" wholly outside.
No variant: D6 says the active tab is in view on arrival, and UX-DR22
rejects a wrapping row and an overflow menu. `DetailTabs` (the keyboard half
since #837) gains `AreaTabs`' mount half, copied rather than shared so that
hook keeps its tested form: on mount it scrolls the `aria-selected` tab into
the row's view with `scrollTo` on the row (never `scrollIntoView`, so the
page does not move), without animation under `prefers-reduced-motion`, to
the last tab start at or before its centring target at which the tab is
whole; it writes the trailing inset `--detail-tabs-tail` so the row's end is
a tab boundary; it marks `data-scroll-start` / `data-scroll-end` and the
fades follow (`.detail-pane-tabs` joins the three `.area-tabs` edge rules).
After a patch it restores the inset, the rest and the marks, and reveals a
selection the server changed; a tapped tab is already in view and scrolls
nothing. The server renders the row with `data-scroll-start`. Measured in
Chromium at 390 px on the seeded demo: "Kurse" rests with "Transaktionen"
first under a left fade; "Termine" rests at the end with no right fade.
At 1200 px with the sidebar the nine tabs fit and the row carries no mask.

### A long label inside an import summary card *(H7.5, pick A, rule ③; issue 909)*

`.import-stat-card .label` (13.6 px, uppercase, 0.04 em tracking) is a grid
item with `min-width: auto`, so "VERRECHNUNGSKONTEN" (about 180 px) could
neither wrap nor shrink: it ran 12 px past its card on the desktop and 23 px
past it — and past the screen — at 390 px. Pick A: the German label carries
a soft hyphen (U+00AD) at the compound joint, "Verrechnungs|konten" (the bar
marks it), so a card too narrow for the word breaks it there as
"VERRECHNUNGS-" / "KONTEN" in every browser, and a wide card shows nothing;
the rule `min-width: 0; overflow-wrap: anywhere` is the floor for any other
unbreakable word in any locale (it breaks without a hyphen, never past the
card). The soft hyphen lives in a card-scoped msgid,
`pgettext("import summary", "Cash accounts")`, used by the preview's and the
result's cards only, so the five other "Cash accounts" keep a plain msgstr.
The invisible-Unicode gate refuses a raw U+00AD; its own mechanism admits it,
an entry in `.unicode-allowlist.txt` with a written reason, and because that
entry can only name a file and a code point,
`test/invariants/soft_hyphen_scope_test.exs` holds it to the one msgstr.
Copying the label may carry the U+00AD in some browsers. The label's size
(13.6 px where the spec's `stat-label` is 12 px) is unchanged here.

### The history's phone row keeps its kebab at its end *(H7.6, rule ④; no issue)*

The history's two-line row has had three children since its row menu
reached the phone — the body, the figures and the kebab
(`#tx-phone-kebab-…`) — while `#transaction-phone-rows .phone-row` still
declared two tracks and a comment saying the row had no kebab. Grid
auto-placement put the kebab on a line of its own under the date, at the
left: every booking grew by the kebab's height (44 px on touch), and the
kebab read as the next row's. The rule now declares `minmax(0, 1fr) auto
auto`, its comment says why, and `.phone-row .row-actions__kebab
{ align-self: center }` keeps the kebab centred when the running balance
adds a third line on the right. The trades rows have no kebab and keep two
tracks.

### The security Overview's figures at phone width *(board 03, rule ④, a conformance repair; issue 1050)*

`.overview-metrics` is two per row under 720 px (this document, and the
`.overview-metrics` rule of `app.css`'s 720 px block), but the reading
surface's `.overview-reading .overview-metrics { repeat(3, minmax(0, 1fr)) }`
(issue 804) outranked it by specificity, so at 390 px the Overview's six
figures stood in three columns of about 105 px: "TAGESÄNDERUNG" ran into
"1Y" and "Durchschnittseinstand" spilled out of its cell. A 720 px block
restates the two columns at the reading surface's specificity,
`.overview-reading .overview-metrics { grid-template-columns: repeat(2,
minmax(0, 1fr)) }`. Board `03-bond-master-data` draws the before (its
phone-only frame) and the after; the bond strip U7 adds is the same grid in
the same column and inherits the rule. Filed at PR γ's opening as issue
1050, under Scope Lock.

## Amendment 2026-10-03 — Dialogs and messages *(Sprint 18 pick H8, Lane U6)*

Board `mockups/ux-design-2026-10-02/08-dialogs-copy` (plan D-8: the after
states, and **A** for the four picks H8.2, H8.4, H8.5 and H8.6; silence
adopted them). Eight repairs of words and small anatomy in dialogs, rows and
messages; each part names what was built.

### The rule dialog's version list *(H8.1, issue 910)*

- **One numbering, the label.** Each entry of "Versions" starts with
  "Version n", the label the version note above the list ("Saving creates
  version 4. Version 3 (7.5 %) is in force since …") and the retire
  confirmation name. The `<ol>` keeps its order but loses the browser's marker and indent:
  `.policy-rule-versions { list-style: none; padding-left: 0 }`, the one
  `app.css` rule of the part. Keeping "1." and dropping the label would have
  left the note's "Version 3" without a counterpart in the list.
- **`role="list"` on the `<ol>`**, because Safari drops the list semantics of
  a list without markers. The author of G12.1-A ("· Operator", "· Agent")
  stays the last word of each entry.

### Deleting a security: the confirmation and "Cannot delete" *(H8.2 = A, issue 918)*

Both texts now say what actually blocks a security's delete (ADR-0044, the
`:restrict` keys of `Lifecycle.ForeignKeys`); the delete path, the API and
MCP are unchanged. Built in `securities/row_context_menu.ex`.

- **The confirmation** (`data-confirm`, before any check, so in general
  terms): "Delete this security? Bookings, quotes, events, research entries
  and policy rules block the deletion. Removed with it: its
  classifications, position targets, bucket assignments and former ISINs,
  ~~each journaled~~ each recorded in the journal, and its logo." (de
  "Dieses Wertpapier löschen? Buchungen, Kurse, Termine, Research-Einträge
  und eigene Regeln blockieren das Löschen. Mit entfernt werden seine
  Klassifizierungen, Positionsziele, Bucket-Zuordnungen und früheren ISINs,
  ~~jede im Journal~~ jeweils im Journal festgehalten, und das Logo.")
  It no longer says research notes are lost: they block. (Amended
  2026-10-07, Sprint 19 PR γ U6's review: "journaled" is R10d's banned
  word in English as "journalisiert" is in German.)
- **"Cannot delete" names what blocks, counted** from the refusal's
  `{:referenced, counts}` (`PortfolixirWeb.ReferenceCounts`, the accounts
  page's "still has" as the precedent): "“Nordwind Industrie AG” still has
  12 bookings, 840 quotes and 3 research entries." (de "„…“ hat noch …"),
  the name in `<bdi>`, the parts in a fixed order (bookings, quotes,
  events, research entries, rule versions), joined "a, b and c" (de "und").
- **The second line, `p.muted`, gives the reason for the way out**, keyed
  on `Delete.remedy/2`:
  - research entries block it: "Research entries are never removed, and no
    merge carries them. Retiring hides the security from the active list;
    everything is kept." — footer Cancel, **Retire instead**;
  - only what a merge carries blocks it: "If it is a duplicate, “Merge
    into…” moves its bookings, quotes and events into the other security.
    Retiring hides it from the active list; everything is kept." — footer
    Cancel, **Merge into…**, **Retire instead** (events move in a merge,
    `merge: :repoint`, so the sentence names them);
  - a rule version without a research entry (rules are refused before the
    count, so only a race reaches it): "A rule version keeps the security
    as part of its rule's history, and no merge carries it. …"
- **Without counts** (a refusal that carried none) one sentence in general
  terms, variant B's: "“…” has bookings, quotes, events or research entries
  and cannot be deleted. Retiring hides the security from the active list;
  everything is kept." The policy-rule state (the rule list) is unchanged
  but for its name, now in `<bdi>`.
- **Words:** "events" / "Termine" for security events, as the merge record
  says; "research entries" / "Research-Einträge"; "policy rules" / "eigene
  Regeln" in the confirmation. At 390 px the three-button footer still
  wraps two labels (the design pass's Scope Lock note, a follow-up).

### Field errors in the security and account dialogs *(H8.3, issue 921)*

German at the field (EXPERIENCE.md, "Language (binding)"); the API and MCP
keep the English messages the domain builds. The mechanism is the dialog's:
it maps by the error's `validation:` key, as the rename dialog already did,
and the domain is unchanged.

- **A plain changeset message goes through the `errors` domain**, as on the
  transaction, rule and research surfaces: "can't be blank" reads "darf
  nicht leer sein", the ISIN check its German sentence.
- **The name guard** (`validation: :name_taken`) reads the rename dialog's
  words, now shared by both dialogs (`PortfolioAccounts.NameConflict`):
  "„Depot 1“ heißt bereits ein anderes Depot. Einen anderen Namen wählen
  oder jenes Depot zusammenführen oder umbenennen." — and for a former name
  "„Depot 2“ ist ein früherer Name von „Depot Süd“ — ein Import unter diesem
  Namen bucht dorthin. Einen anderen Namen wählen oder ihn bei „Depot Süd“
  entfernen." The holder is named by its name, never by its internal number.
- **The two taken-name sentences address no one.** They were the only
  `msgstr`s in `default.po` that said "Sie" ("Wählen Sie …, oder führen Sie
  … zusammen"); EXPERIENCE.md's impersonal voice binds, so they now read as
  above, in the rename dialog too.
- **The currency freeze** (`validation: :frozen`) has words of its own,
  with the page's nouns and counts (`PortfolixirWeb.ReferenceCounts`): "is
  frozen once referenced (2 bookings, 1 quote)" / "steht fest, sobald etwas
  darauf verweist (2 Buchungen, 1 Kurs)". The counts are read when the
  error is shown, as the domain read them when it refused.
- **Not covered here, named:** the security merge dialog's refusal line
  and the snapshot form also interpolate changeset messages by hand, and
  they print the raw field key in front of each ("name can't be blank").
  Translating the message alone would leave a half-German line, so they
  wait for a story that gives their fields labels too. *Amended 2026-10-31
  (issue 1191, Sprint 21 board `mockups/ux-design-2026-10-09/08-shared-copy`):*
  the security merge dialog's refusal line now states the changeset as the
  Imports page does (`FieldLabel.changeset_message/1`): the field by its
  label, the message through the `errors` domain.
- **The named-record refusals read German on the screen** *(issue 1191,
  Sprint 21 γ8; H8.8, ADR-0054)*: the ten sentences
  `PortfolixirWeb.NamedRecordRefusal` swaps in for a refusal that names
  another security or account (a current or former ISIN, a former name)
  are `errors` msgids with German translations, the record by kind and id
  and its stored name as a binding: "Frühere Namen enthalten „Tagesgeld“,
  einen früheren Namen von Verrechnungskonto #12 in diesem Portfolio"
  (rename) and "Nichts wurde zusammengeführt: Eine Zeile ließ sich nicht
  schreiben (Frühere ISIN ist als frühere ISIN von „Larkspur Rail AG“
  (Wertpapier #31) erfasst). Erneut prüfen." (merge). Both dialogs name the
  field by its label (`FieldLabel.label/1`), so a sentence never starts with
  its verb ("include …") or a raw key ("former_isin"). The API and the MCP
  companion keep the agent's English sentence: only the screen's path swaps
  it.
- **The account dialog's text fields are tied to their errors** (K13,
  board 07; UX-DR13's error association): each `.field-error` carries an
  id, and its field `aria-invalid` and `aria-describedby` naming it. A name
  the text rule refuses reads the `errors` domain's message under the
  field ("darf keine Steuerzeichen und keine Zeilenumbrüche enthalten"),
  and such a new tag the dialog's alert "Neuer Tag darf keine Steuerzeichen
  und keine Zeilenumbrüche enthalten." The Imports page's bucket-tag field
  answers in the same words.
- **The tax statement form** (H36, board 07) names every refused field by
  its label in its problem note (`#tax-form-error`): "Steuerpflichtige
  Person: darf keine Steuerzeichen und keine Zeilenumbrüche enthalten", the
  message through the `errors` domain; a meta-test walks every field the
  form can be refused on. The holder field carries `aria-invalid` and
  points at the note, as the institution and date fields do.

### The plan editor's Σ under 100 % *(H8.4 = A, issue 969)*

D3 above fixed the remainder row; this is the editor's half of it, built in
`classifications_live.ex` `soll_editor/1` and `put_sum/1`.

- **✓ means exactly 100 %, ✗ means above it.** The Σ row's cell reads
  "100% ✓" at exactly 100 %, and "104% ✗" with `is-target-mismatch` (the
  warning colour) above it, unchanged. **Under 100 % the Σ carries no glyph
  and no colour** ("92%"): next to 92 % a ✓ would contradict the row below
  it, and a ✓ that means "complete" in one state and "not wrong" in another
  means two things.
- **The remainder row** `tr.soll-row--remainder` is the `<tfoot>`'s last
  row, under the Σ, only while the Σ is under 100 % (no row reads "0 %"):
  "Not allocated" (de "Nicht verteilt" — not "Nicht zugeordnet", which is
  Allocation's Unassigned bucket; it matches the basis line's "allocated
  portion") and 100 − Σ in the page's number format, in the Σ's tabular
  slot (`data-role="soll-remainder"`). No input, not selectable. The `app.css`
  rule of the part: the row at ordinary weight, no border of its own, no top
  padding, the label in `{colors.text-muted}`.
- **One formula.** The remainder is 100 − the live Σ, cash target included,
  as `Allocation.unallocated_remainder/1` reads it from a top-level sum that
  includes cash — except on the built-in currency tree, where Allocation
  distributes cash into the currency categories and leaves the cash target
  out of its sum while the editor still counts it. That divergence predates
  this part and is recorded as a follow-up, not settled here.
- **The finding surface moves above 100 %.** The review rubric's walkthrough
  alarm is "a plan above 100 %", and `priv/demo/finding_surfaces_seed.exs`
  seeds one (a 20 % cash target on the demo's 85 % categories).

### The accounts rename dialog: the invisible-character notes *(H8.5 = A, issue 966)*

The G20 note (`AppShell.invisible_text_note/1`) in the rename dialog of
Accounts & depots, `portfolio_accounts/rename_dialog.ex`.

- **The current name** (A and B alike): one `attention` note after the form,
  before the former-name hint, `subject: :name`, following the field
  (`texts={[@name]}`) as in the rule dialog: "The name contains 1 invisible
  character. Typed in anew, it is clean." (de "Der Name enthält 1
  unsichtbares Zeichen. Neu eingegeben ist er sauber."), the name spelled
  `[U+XXXX]` behind "Name with the characters made visible". Typed in anew,
  it goes.
- **Former names are marked too (A).** Retyping is the remedy, and it turns
  the old spelling into a former name (former names are written without the
  text check), so after it the list shows "Depot Nord" under an account
  named "Depot Nord". When any former name carries such characters, a
  second note sits inside the open "Former names", above the list: "A
  former name contains 1 invisible character. An import that writes it
  exactly so keeps booking to this depot." (de "Ein früherer Name enthält 1
  unsichtbares Zeichen. Ein Import, der ihn genau so schreibt, bucht weiter
  auf dieses Depot."; "… to this account." / "… dieses Konto." for a cash
  account). Several marked: "Former names contain 3 invisible characters. An
  import that writes one of them exactly so …". Its disclosure "Names with
  the characters made visible" (de "Namen mit sichtbar gemachten Zeichen")
  spells each affected former name, those that arrived by a merge included.
  The list row carries no mark: the disclosure says which name it is.
- **The third subject of the note**, `:former_name`, with its sentence,
  plural and summary; the remedy sentence is the dialog's, per kind. The
  `app.css` rule of the part: `.rename-dialog details > .data-note {
  margin-top: var(--space-1) }`, one step below the summary, as the list.
- **Why A:** the former-name list is the one list in this dialog that can be
  edited, and whether that entry is removed decides whether an import still
  finds the account; the MCP companion already gives the agent the escaped
  spelling.

### The securities list when a row action finds its security gone *(H8.6 = A, issue 920)*

Built in `securities_live.ex` (`vanished/2`); the API and MCP are unchanged.

- **Reload, with one note.** A row action whose security was deleted or
  merged away since the list loaded (the API, MCP, another tab) no longer
  just closes the menu: the list reloads, and the page's inline result slot
  carries a `note` (UX-DR17: context, nothing is wrong): "“Meridian Global
  Equity ETF · XS0000000025” was merged into Meridian Global Equity ETF ·
  XS0000000017 meanwhile; the list is reloaded." (de "„…“ wurde inzwischen
  in … zusammengeführt; die Liste ist neu geladen."), or "“Helios Solar
  Systems SE” was deleted meanwhile; the list is reloaded." (de "„…“ wurde
  inzwischen gelöscht; die Liste ist neu geladen."). The delete's own "not
  found" branch says the same.
- **The names are the stale list's**, twins told apart as its rows were
  (`SecurityNames.label/2`); each sits in `<bdi>` (H8.8). A merge links the
  survivor, the end of `Lifecycle.merge_chain_end/2`'s chain, to its detail
  with the list's filters; a chain that ends at a deleted row reads as
  deleted.
- **What pointed at the security goes with the row:** a detail pane on it
  closes (the URL drops its id; the note stays across that patch), and an
  open edit dialog, "Cannot delete", the logo dialog or a merge's first step
  on it close too.
- **Why not silent (variant B):** for a delete the row going is what was
  asked for; for Edit, Retire or Merge into… it is not, and a row vanishing
  without a word reads as a lost click.
- **The note is brought to the operator, and takes the focus** (the
  closing act's finding; board
  `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G1). The slot
  sits above the filters, so the note landed far above the window (measured
  −1142 px at 1280, −2611 px at 390) while the focus fell to `<body>` with
  the menu item. As H2's A6 does for a booking gone meanwhile: the slot
  carries `tabindex="-1"` (`AppShell.inline_result`'s `focusable`), and on
  this path only the page pushes `focus-into-view` with the slot's id; the
  layout's listener scrolls it to the top of the window — below the sticky
  top bar, by `#securities-action-result { scroll-margin-top }` — and
  focuses it without a second scroll. A keyboard user sees the house ring
  (`:focus-visible`, 2 px accent, offset 2 px); the next Tab reaches the
  survivor's link and the dismiss. Ordinary results land where they always
  did and move no focus: their control is still on the page. Never `<body>`
  (WCAG 2.4.3).

### Merge records: the result phrase and empty merges *(H8.7, issue 1032, the UI half)*

Built in `portfolio_accounts/merge_records.ex` and
`securities/merge_preview.ex`; the merge record's payload and
`GET /api/v1/merges` are unchanged.

- **The security phrase counts every removal**: "142 bookings moved, 2
  duplicates removed, **1 split collapsed**, 30 quotes added" (de "… 2
  Duplikate entfernt, 1 Split zusammengelegt, 30 Kurse ergänzt"), in the
  merge record list and in the result right after the merge ("Merged into
  …: …"). It uses the open line's own msgid (`pngettext("merge record",
  "%{count} split collapsed", …)`), after the duplicates. No total ("3
  removed") as an account merge reads: it would mix the operator's choice
  (duplicates) with an automatic step (a same-day split).
- **An empty merge reads "nothing to check" for every kind** (de "nichts zu
  prüfen"). The rule is in the words: the check line keys on the source
  having moved nothing — no booking moved, none removed. The cash writer
  checks today and the target's own booking dates, so its day count alone
  read "Balance confirmed on 3 days" for an empty source merged into an
  account with history; a payload change (the writer counting nothing when
  nothing moves) would have needed a contract entry and was not taken.
- **The liveness half changes no picture** and is not built here: the page
  already resolves a later-merged or deleted target from its own rows.

### Stored names in results and headings *(H8.8, issue 968)*

The `<bdi>` bullet of the G20 amendment above, carried to the results and
headings it named as a follow-up. One helper, `PortfolixirWeb.StoredText`,
replaces the rule dialog's own `frame/1` and `isolated/1`: the caller
translates with `StoredText.slot(:name)` in place of each stored value, and
`StoredText.isolate/2` escapes the translation and sets each stored value in
its own `<bdi>`. An inline result's message may be that markup (it was
`:any` already).

- **Results:** the securities row actions ("Retired %{name}", "Reactivated
  …", "Marked … as benchmark", "… is no longer a benchmark", "Deleted …",
  "Created …", "Updated …", the raced delete), the security merge's "Merged
  into %{target}: …", the account merge's "Merged %{source} into %{target}:
  …", the account page's raced delete, and the import's remembered-name
  lines (each of their names).
- **Headings:** "Rename — %{name}", "Merge %{name}" (accounts and
  securities), "Set balance — %{name}", "Release manual quotes — %{name}",
  "Buckets for %{name}", "Comparison against “%{name}”", and the rule
  dialog's "Change rule — “%{name}”" as before. A heading that ends with the
  name renders the same either way and is isolated anyway, so the rule has
  no exceptions.
- **The picture changes only for such a name**: a stored U+202E with no
  U+202C after it reverses up to the end of the `<bdi>`, so "Nordwind
  Industrie AG stillgelegt" keeps "stillgelegt", and "Depot Nord
  zusammenführen" keeps "zusammenführen"; the name itself still reads oddly,
  and the G20 note marks it where it is renamed. No `app.css` rule:
  `<bdi>` isolates by itself.
- **Not covered, stated:** attribute strings — `aria-label`, `title`,
  `data-confirm` — cannot hold `<bdi>`; they keep the plain name. Running
  text inside a dialog's body that names a stored name (the merge previews'
  sentences, the plan editor's labels) is not a result or a heading and is
  left as it is.
- **One body sentence joined, for its punctuation:** the split wizard's
  first sentence ended with the security's name and added its own full stop,
  so a name ending in an abbreviation read "… Namens-Aktien o.N..". It now
  quotes the name, in `<bdi>`, and goes on after it with a comma — "Stock
  split for “%{security}”, the ratio as new:old shares — …" (de "Aktiensplit
  für „…“, das Verhältnis als neue:alte Aktien — …") — so no name's last
  character meets a full stop of the app's (the closing act's finding;
  board `mockups/ux-review-2026-10-03/03-gamma-surface-repairs`, G7).
  *Amended 2026-10-31 (issue 1208, Sprint 21 γ1; board
  `mockups/ux-design-2026-10-09/01-overview` ⑥):* a sentence that ends its
  name list with the app's own full stop takes **one shared helper**,
  `PortfolixirWeb.StoredText.ending_on/3`: a list whose last name ends in
  "." takes the msgid written without the stop, its own twin in the
  catalog, so the translation decides where its sentence goes on and is
  never rewritten. The list it covers: the Overview total's note ("Nicht in
  der Summe: …", M6 of #1081, moved onto the helper), the closed-trades
  card's two exclusion sentences ("… fehlt bei den Trades: Larkspur Rail
  Corp. Das Nachladen der Wechselkurse steht unter „Alle Trades“." and the
  unconvertible sale's), and the Trades facet's two ("… und ist aus jeder
  Summe ausgeschlossen: Larkspur Rail Corp."), each with a test.

## Amendment 2026-10-03 — Deleting a booking, and Edit on the kinds the drawer does not book *(Sprint 18 picks H2 = A and H2b = A, U1; issue 912)*

Board `mockups/ux-design-2026-10-02/02-booking-delete`, variant A of both
questions (plan D-8; silence adopted them). The closing act's repairs —
R1–R10, cited below where they change the anatomy — are boarded before and
after in `mockups/ux-review-2026-10-03/02-delete-dialog-repairs`. The missing human view of the
API's and MCP's delete (plan D-6): the screen now deletes every kind of
booking, a split as the one fact it was booked as. Built in
`PortfolixirWeb.Transactions.BookingDeleteDialog` (the dialog, its words and
its write), `TransactionManagementLive` (the row menu, the notes-only
drawer) and, for the link from **Record split**, `SplitWizardDialog` and
`SecuritiesLive`. The writes are the API's: `Ledger.delete_transaction/2`
for a booking, `Splits.delete_split/2` for a split — every row of the event,
in every portfolio, in one journaled step (its API and MCP twins are
`DELETE /api/v1/splits/:transaction_id` and `portfolixir.splits.delete`, an
admin tool).

### The row menu *(A1)*

- **Edit · Delete…** on every history row of every kind, Delete last, in
  `.row-context-menu__item--danger` with the trash glyph: the order by
  consequence of the accounts and securities menus. The ellipsis says a
  dialog follows, as in "Merge into…".
- **The phone sheet names its row**: the menu passes `caption_name`, the
  `row_name/2` the kebab's label already composes, and `caption_kind`
  "Transaction" — "Kauf, Global Aktien ETF, 22.09.2026 · Transaktion". The
  sheet said nothing about its row before. The kind is one span
  (`.row-context-menu__kind`, `white-space: nowrap`) glued to the name's
  last word by a no-break space, so a long name — a twin's — wraps inside
  itself and "22.09.2026 · Transaktion" moves as one piece: no line starts
  with "·" or holds the kind alone (closing act R10g; `AppShell.row_menu`,
  so the accounts' sheet too).

### The dialog *(A2–A6)*

- **Shape.** A native `<dialog class="modal booking-delete-dialog">` on the
  `ModalDialog` hook, titled "Delete transaction" ("Transaktion löschen"),
  the quote release's narrow destructive modal: `.booking-delete-dialog`
  joins the `.quote-release-dialog` selector lists (460 px; under 720 px the
  merge dialog's bottom sheet, the confirm on its own line above Cancel,
  44 px buttons) — rule ①, a list membership, not a copy.
- **The booking, said back** (rule ②): `.booking-delete__subject`, a
  bordered box (`--color-border`, `--radius-md`, `--color-bg`, padding
  `--space-2` `--space-3`) holding the history's own phone-row parts at every
  width — "22.09.2026 · Kauf" over "Global Aktien ETF · Depot 1" (a transfer
  "Girokonto → Tagesgeld"), and on the right the signed amount the history
  shows over its size ("40 × 62,50"; one unit "1 Stück", English "1 unit").
  The menu no longer hangs at its row once the dialog is open; the box says
  which row was meant. It is built from the row **as stored now** (R6): the
  booking is read again when "Löschen…" is chosen, as Edit reads it, and a
  row gone since answers A6 at once.
  - **A twin security** (a name another security carries) is named as the
    row's kebab names it, with its ISIN — else its ticker, else "Nr. …":
    "Global Aktien ETF · DE000SYN0A17 · Depot 1", for a booking and a split
    alike, and so is the result (R4).
  - **The account it names** is the one the sentence names: a booking that
    moves shares names its depot, one that moves only cash its cash account,
    even when it carries a depot (an imported dividend; R10f).
  - **Each stored name sits in its own `<bdi>`** (H8.8), the " · " and
    " → " outside (R7); the subject line is one inner span, the single flex
    item of `.phone-row__ids`.
  - **A long unbroken name wraps inside the dialog**: `.booking-delete-dialog
    .hint` and `.booking-delete__subject .phone-row__ids > span` take
    `overflow-wrap: anywhere; min-width: 0`, so at 390 px nothing widens the
    sheet (R8; the closing act measured 28 px over).
- **What changes, concretely** — one `.hint` sentence built from
  `Projection.effects/1`, the one reducer per kind, read in reverse, so no
  sentence is written per kind: the quantity legs first, then the cash legs,
  "Danach hält Depot 1 40 Stück Global Aktien ETF weniger, und Girokonto hat
  2.504,90 EUR mehr." (the cash leg is the cash the booking moved, fees
  included). **A quantity is stated at today's count** (R1): each depot's
  position today with and without the booking, the holdings' own fold, so a
  buy of 10 before a 2:1 split reads "20 Stück weniger" (a 1:2 reverse
  split "5"), for sells, deliveries and transfers alike; the box keeps the
  booking's own figures. A set balance has its own sentence ("Danach trägt
  Girokonto keinen am 30.09.2026 gesetzten Saldo mehr; sein Stand folgt
  wieder den Buchungen."). **Where a later set balance anchors an account
  the booking moves** (ADR-0009), that account's clause carries its bound
  and the next sentence says from when nothing changes (R2): "… und
  Girokonto hat bis zum 30.09.2026 2.504,90 EUR mehr. Ab dem am 01.10.2026
  gesetzten Saldo bleibt der Stand von Girokonto unverändert." — each
  account bounded by its own first set balance on or after the booking's
  day. A balance set on the booking's own day applies after it, so the
  account changes on no day and the clause names no amount: "… und der
  Stand von Girokonto bleibt, wie er am 22.09.2026 gesetzt wurde." Then the
  general sentence: "Bestände, Kontostände, Rendite und Trades werden ohne
  diese Buchung neu berechnet." Stored names sit in `<bdi>` (H8.8).
- **The journal, honestly:** ~~"Das Journal behält die Buchung mit allen
  Werten; zurückholen kann die Oberfläche sie nicht."~~ **Amended 2026-10-07
  (issue 1090, Sprint 19 PR γ U6; board
  `mockups/ux-design-2026-10-04/08-copy-dialogs` ⑥):** "Das Audit-Journal
  hält die Löschung mit allen Werten fest; wiederherstellen lässt sich die
  Buchung nicht." (English "The audit journal records the deletion with
  every value; the booking cannot be restored.") — what the journal keeps
  is a record of the deletion, not the booking, which the first-look
  persona read as both kept and gone. Hence danger, not primary, as in the
  quote release.
- **An imported booking (A3)**: one `attention` data note — "Diese Buchung
  stammt aus einem Import. Gelöscht, kennt der Import sie nicht mehr: Ein
  erneuter Import derselben Datei bucht sie wieder." (plain words, R10d; it
  said "Inhalts-Hash" before). The behaviour is unchanged (plan D-6); the
  note says it.
- **The band foot**: Cancel (ghost, `autofocus`, so the dialog opens on it),
  the spacer, then `.button-danger` naming the act. **One confirmation**:
  no `data-confirm` after it. The issue-765 rule ("every destructive control
  carries data-confirm") keeps its exception where a destructive dialog is
  itself the confirmation — the quote release, this delete — and the
  `layout_view.ex` note says so.
- **After (A5)**: the page's own ~~`.alert-success`~~ result slot, "Transaktion
  gelöscht: Kauf · Global Aktien ETF · 22.09.2026."; the row is gone and the
  month subtotal follows (since 2026-10-07 the head's count, issue 1083).
  **Gone meanwhile (A6)**: ~~`.alert-error`~~ "Diese
  Transaktion existiert nicht mehr.", the history reloaded — the one refusal
  the API states. *Amended 2026-10-07 (issue 1064, pick J7 = A):* the slot is
  `AppShell.inline_result` (`#transactions-result`): A5 is a note
  ("Hinweis", the asterisk), A6 a problem ("Problem", the octagon), each with
  its dismiss; under coral in the dark theme the two alerts were
  pixel-identical and said no word. The dialog warns about nothing the API does not check (no
  dependency check: a later sale may lose its purchase).
- **Focus** (R3, WCAG 2.4.3). The dialog's opener, the menu item, is gone
  when it opens, and after a delete so is the row. The `ModalDialog` hook
  takes the opener while it is on the page; else the first visible of
  `data-focus-return` — the row's kebabs, `#tx-kebab-<id>` and
  `#tx-phone-kebab-<id>`, whichever this width shows — so Abbrechen, Esc
  and × leave the page where it was with the ring on the row's kebab; only
  when the row is gone (a confirmed delete, A6) does `data-focus-fallback`
  take it: the history's heading (`#transaction-history-heading`,
  `tabindex="-1"`), or **Record split** on the security's page. The focus
  moves only when it went with the dialog. A result the close shows
  (`data-focus-result`, the page's ~~`[data-role="page-result"]`~~ shown
  note, `#transactions-result .data-note` since 2026-10-07) comes into
  view first, then the target takes the focus without scrolling and is
  brought into view only when it is out of it; the result, the heading and
  the kebabs land below the sticky top bar (`scroll-margin-top:
  calc(var(--topbar-height) + var(--space-3))`). The Edit drawer, buy/sell
  and notes-only, returns the focus the same way on every exit — it fell to
  `<body>` before — and "Notiz gespeichert" is in view when it shows.

### A split, deleted whole *(A4, A7, A8)*

- **"Delete…" on any split row** opens the same dialog titled "Split
  löschen": the box reads "15.09.2026 · Split" over the security, "2:1" over
  "2 Zeilen"; "Der Split ist in 2 Portfolios gebucht, Hauptportfolio und
  Sparplan-Portfolio; beide Zeilen werden in einem Schritt gelöscht.";
  "Danach zählen die Bestände von Kestrel Robotik SE ab dem 15.09.2026
  wieder ohne den Split, und das Diagramm rechnet seine Kursreihe ohne ihn;
  gespeicherte Kurse bleiben, wie sie sind."; "Das Audit-Journal hält die
  Löschung beider Zeilen fest." (amended 2026-10-07, issue 1090: the
  delete dialog's verb, where it said "the journal keeps both rows").
  The confirm reads "Split löschen (2 Zeilen)". The result: "Split
  gelöscht: Kestrel Robotik SE · 2:1 · 15.09.2026, 2 Zeilen." **A split in
  one portfolio names no row** (R10d): the box shows the ratio alone, "Der
  Split ist nur in Hauptportfolio gebucht.", "Das Audit-Journal hält die
  Löschung des Splits fest." (amended 2026-10-07, issue 1090; it said "Das
  Journal behält den Split."; three rows and more: "… die Löschung aller 3
  Zeilen fest"), the confirm "Split löschen", the result "Split gelöscht:
  Kestrel Robotik SE · 2:1 · 15.09.2026."
- **The confirm keeps to the rows the dialog listed** (R5). The dialog
  carries the event — security, date, normalized ratio — and the ids it
  listed; the confirm reads the event's rows again, anchors the delete on
  any of them still stored, and holds it to the listed ones under the
  event's lock (`Splits.delete_split/3`, `only:`). The row it was opened
  from deleted alone meanwhile: the rest are deleted as promised. A row the
  dialog did not list (a re-book in another portfolio): nothing is deleted
  and the dialog shows the new state with the merge dialogs' changed-plan
  note, an `attention` data note in a `role="status"` region at the head of
  the body (`.booking-delete__region`, which takes no room while empty):
  "Der Split hat sich geändert, während dieser Dialog offen war. Nichts
  wurde gelöscht; der Dialog zeigt jetzt den neuen Stand." — confirmed
  again, it deletes what it now lists. No row left: A6.
- **A7, the split drawer's help line gets its way**: "Stichtag, Verhältnis
  und Wertpapier eines gebuchten Splits stehen fest. Ein falscher Split wird
  gelöscht und danach am Wertpapier mit „Split erfassen“ neu erfasst." and
  the `.link-button` **Split löschen…**, which closes the drawer and opens
  the dialog — never a dialog from a dialog (UX-DR9). This supersedes the
  "without a link" of the G12.3 amendment. Under `pointer: coarse` the
  remedy is a 44 px target — `.form-help .link-button` joins the coarse
  rule of `.data-note__body .link-button` (H6.1: 13 px block padding given
  back as a negative margin, so the line keeps its height) — and on
  keyboard focus it draws the 2 px accent ring (R9).
- **A8, "Record split" links to it.** The conflicting-ratio warning names
  the booked ratio — "Für dieses Wertpapier ist an diesem Datum bereits ein
  Split mit anderem Verhältnis gebucht (2:1). Die Buchung wird abgelehnt,
  solange er steht, und die Vorschau zeigt keine Stückzahl danach." (the
  second clause amended 2026-10-07, pick J8 = A: Components → Amendment
  2026-10-07 → The split wizard under a conflicting ratio) — and carries
  **Gebuchten Split löschen…**; the booking
  refusal (a conflicting or an already booked split) carries the same link.
  It closes the wizard and opens the dialog on the security's page, so the
  delete and the rebooking happen in one place. `.alert-warning
  .link-button` and `.alert-error .link-button` take the same 44 px coarse
  floor and accent `:focus-visible` ring as the drawer's remedy (R9). The board's fallback (a link
  to the history) was not needed: the dialog is one function component
  with one handler per page.

### Edit on the kinds the drawer does not book *(H2b = A)*

- **The notes-only drawer** is the G12.3-A split state, generalised to
  every kind outside buy and sell (the drawer books only those, AGENTS.md
  goal 4). The same `dialog.detail-pane.booking-drawer`, titled "Edit
  transaction"; the sub line says the limit before anything is tried — "Die
  Art „Dividende“ bucht die Oberfläche nicht; hier ändert sich nur die
  Notiz, und das Journal hält die Änderung fest." (a set balance: "Ein Saldo
  wird unter Konten & Depots gesetzt; …"; a split keeps its own). English
  names the kind as a kind — "The screen does not book the kind
  “Interest”; …" — never with an article that fits no label (R10a), and all
  three say "the journal records the change", never "journaled" (R10d).
- **The facts, disabled**, with the words the history and the drawer
  already use, the fields following the kind's stored fields: Typ and Datum
  (a split: Stichtag), then the security where the booking has one, and per
  kind — a cash kind its Verrechnungskonto, "Betrag (EUR)" and, for a
  dividend or interest, "Steuern (EUR)" (*amended, Sprint 21 α11, issue
  1213, board `mockups/ux-design-2026-10-09/03-history-drawer`:* both name
  the **cash account's** currency, the history's rule, never the booking's:
  a USD security's dividend credited 80,00 EUR reads "Betrag (EUR)", where
  it read "Betrag (USD)"; a transfer's and a set balance's currency is their
  account's already, so their labels do not change); a cash transfer "Von
  Konto" and "An Konto" and its amount; a delivery its Depot, Stückzahl and Preis; a security
  transfer "Von Depot", "An Depot" and Stückzahl; a set balance its account
  and "Saldo (EUR)"; a split its ratio. Ids are general now: `#note-form`,
  `#booking-facts`, `#booking-edit-help`, the fields `note[…]`. A figure
  reads with the digits it was stored with, trailing zeros trimmed and at
  least two places — a price of 41,1234 stays 41,1234, an amount of 1500
  reads 1.500,00 (R10c; it was rounded to two before). *Amended 2026-10-07
  (the Sprint 19 PR γ closing act):* every stored digit up to four decimal
  places, so a price the PP JSON importer derived at scale 6 (72,621176)
  reads 72,6212 — the history's Price column, which shares the rule, says
  why (Transactions — the target vocabulary). *Amended again the same day
  (the closing act's cascade, layer 2):* a figure under 1 keeps at least
  three significant digits (0,000045 stays 0,000045, 0,001234 reads
  0,00123), so no non-zero figure reads as zero.
- **The help line** states the limit and both correction paths where the
  correction is tried (UX-DR26): "Datum, Beträge und Konten dieser Buchung
  stehen hier fest; die Oberfläche bucht nur Käufe und Verkäufe. Korrigiert
  wird die Buchung über API oder MCP, oder sie wird gelöscht und neu
  importiert." — for a booking an import brought in (`import_hash` set);
  any other came over the API or MCP and reads "…, oder sie wird gelöscht
  und dort neu gebucht." (R10e); a set balance "…oder er wird gelöscht und
  unter Konten & Depots neu gesetzt" — and carries **Löschen…**, opening
  the delete dialog.
  The Notes field stands open under it, with **Notiz speichern** and
  **Abbrechen**; a booking save pushed at this drawer changes nothing.
- **Stated, not settled here:** the API's and MCP's update corrects every
  field of these kinds in place; the screen changes only the note. That
  two-way gap is outside this pick (the design pass's Scope Lock) and the
  help line is its stated limit until it is built. Dialog count: one more
  native dialog — eighteen `<dialog>` elements in `lib/portfolixir_web/`,
  still with zero `aria-modal`.

## Amendment 2026-10-03 — Securities detail: bond master data and key metrics *(Sprint 18 pick H3 = A, U7; issue 330)*

Board `mockups/ux-design-2026-10-02/03-bond-master-data`, variant A (plan
D-8; silence adopted it): the bond's data in the Overview, not a tab of its
own. Built in `PortfolixirWeb.Securities.BondStrip` (the block and the
two-scales note), `SecurityFormDialog` (the bond section) and
`PortfolioLive.data_quality/1` (the Wealth finding), over
`Portfolixir.Portfolios.Bonds.reading/2` — the reading the API's
`GET /api/v1/securities/:id` serves as `bond`, so the screen and the agent
read one set of figures (ADR-0052). Nothing renders for any asset class
but `bond` and `government_bond`, read as the effective class.

### The bond block *(A1, rule ①)*

- **Placement.** One more block in the Overview's main column, directly
  under the six figures and above the chart: `section.bond-strip`
  (`data-role="bond-strip"`). Its heading "Anleihe" is an `h3` in the
  overview-card head voice — `.bond-strip__head h3` joins the
  `.overview-card__head h3` rule — because it is the one thing that tells
  the two grids apart. The grid **is** `.overview-metrics`, three by two,
  two per row under 720 px (rule ④, which issue 1050 carried); the basis
  line **is** `.detail-tab-hint`, as under the ADR-0047 grid.
- **First row, what was entered:** *Fälligkeit* (the date through
  `Format.date`, "15.06.2031" — ISO until 2026-10-07, Sprint 19 U3; sub-line
  "Emission <date>" when an issue date is set), *Kupon* ("2,5 %" with the
  unit "p. a."; sub-line *jährlich* or *halbjährlich*, or *keine
  Zinszahlung* for a zero coupon), *Nominal im Bestand* ("10.000,00" with
  the face value's currency; sub-line "100 Stück × 100 EUR · Stückelung
  1.000 EUR" — the hundredth convention as a sum, the denomination beside it
  so "Stück" and "Stückelung" are not read as one unit; "—" while nothing is
  held).
- **Second row, what follows, each under its input:** *Restlaufzeit* ("4 J.
  8 M."; sub-line "4,70 Jahre ab <today>"), *Laufende Rendite* ("2,57 %";
  sub-line "2,5 ÷ 97,25 (<quote date>)", or "2,5 ÷ 98,5, letzter eigener
  Handelspreis" while the valuation prices by the own trade, board A4),
  *Rendite bis Fälligkeit* ("≈ 3,17 %"; sub-line *linear angenähert*).
  What is computed — the yields and the years — at two places; what is
  stored — the coupon, the price in the ratio line, the quantity and the
  denomination — as stored, trailing zeros trimmed (`Format.exact`): a
  coupon of 4,125 % reads "4,125 %" and its ratio "4,125 ÷ 97,125", never
  "4,13 ÷ 97,13" beside a yield computed from 4,125 (closing act on U7,
  finding 2; board `ux-review-2026-10-03/04-bond-repairs` B1).
- **The basis line** (`data-role="bond-basis"`) says once what the figures
  are, how they are made and what they leave out: coupon and price in
  percent of face, one unit a hundredth of the nominal, so the price is also
  the price per unit; current yield = coupon ÷ price; the remaining term in
  calendar days from today, a year of 365 days; the yield to maturity
  linearly approximated, (Kupon + (100 − Kurs) ÷ Restlaufzeit in Jahren) ÷
  Kurs, without compounding; without accrued interest, fees and taxes;
  reported, not evaluated.
- **One deliberate departure from the board:** the coupon's sub-line names
  the frequency, not a payment day ("am 15.06."). The master data carries no
  coupon date, and taking it from the maturity is an assumption the screen
  does not make.

### Its states *(A2–A4)*

- **Nothing entered** (no coupon, no maturity, no denomination — a fresh
  import): one sentence instead of six dashes, "Kupon, Fälligkeit und
  Stückelung sind nicht erfasst; ohne sie gibt es keine Restlaufzeit und
  keine Rendite.", whose remedy **Anleihedaten erfassen…** is a
  `.link-button` opening the same dialog as *Edit* (UX-DR17: the remedy is
  a child of its sentence). Under a coarse pointer it is a 44 px target in
  place, by the H6.1 rule (*The remedy inside a data note*), of which it is
  the second selector. The nominal stands under it as a hint, with the
  convention, since it needs no master data.
- **Partly entered:** the grid; a cell whose input is missing reads *nicht
  erfasst*.
- **Not computable:** *nicht berechenbar*, the reason in the sub-line —
  *fällig*, *kein Kupon erfasst*, *keine Fälligkeit erfasst*, *kein Kurs*,
  or "Handelspreis 0,984 je Stück, keine Prozentnotiz" when the yields
  would fall back to an own trade price of at most 5 (the two-scales band's
  mirror, 100 ÷ 20; closing act on U7, finding 3, board
  `ux-review-2026-10-03/04-bond-repairs` B2). No percent figure stands in
  either cell then: "254,07 %" from 2,5 ÷ 0,984 is a booking of the
  nominal, not a yield. The guard is silent without a quote, so the reason
  is the only place the unit scale shows before one is stored.
- **Matured** (on and after the maturity date): the term reads *fällig*,
  sub-line "seit <date>", and both yields *nicht berechenbar · fällig*. No
  redemption amount is computed; a redemption is a booking.
- `.overview-metric__sub time` and `.overview-metric__sub .nowrap` keep a
  date and a figure with its unit whole at 390 px (rule ③).

### The dialog's bond section *(F1, F2, rule ②)*

- `fieldset.bond-fieldset` (`data-role="bond-fields"`), legend
  "Anleihedaten", between the master data grid and the raw-quotes toggle,
  present while the asset-class select reads *Anleihe* or *Staatsanleihe* —
  on create (search, manual) and on edit alike; the dialog's `form_change`
  re-renders it as the select changes. Since 2026-10-06 (issue 1068, D-15)
  it is also present while the select reads blank on the edit of a security
  that stores a maturity date or a coupon — the data that makes it a bond —
  so that data can be seen and cleared where it was entered (same anatomy,
  no new board). `.bond-fieldset` **joins the
  `.settlement-fieldset` selector lists**: the same block shown only when it
  applies, not a copy.
- Fields: *Kupon p. a. (%)* and *Stückelung (Nennwert)* follow the
  numeric-input rule (`inputmode="decimal"`, `class="num"`, read by
  `DecimalInput` in the page's locale — "2,5", not "0,025"); *Zinszahlung*
  a select of two words, *jährlich* and *halbjährlich*, never the stored
  value; *Fälligkeit* and *Emissionstag (optional)* ISO text fields
  (UX-DR19); *Währung des Nennwerts* a currency select that starts on the
  security's currency and is written only beside a *Stückelung*: a save
  that sets no denomination stores no currency, so the preset is never
  written behind the operator's back (closing act on U7, finding 8; the
  select's picture is unchanged). One `.form-help` line states the convention ("Im
  Bestand ist ein Stück ein Hundertstel des Nominals: 100 Stück sind 10.000
  Nominal. …").
- **Errors on their field**, in the page's language (F2): the ambiguity
  message of `DecimalInput` under a grouped figure, "muss nach dem
  Emissionstag liegen" under a maturity on or before the issue date, the
  bounded-date and range messages likewise. Nothing is stored on a refusal.
  **One round:** a figure `DecimalInput` refuses stops the write, but the
  rest of the form is still checked by the security's changeset, writing
  nothing, so "1.000" as the coupon and a maturity before the issue date
  show both errors after one save, as board 03 draws them (closing act on
  U7, finding 7; board `ux-review-2026-10-03/04-bond-repairs` B5).
- **Nothing is required**; while editing, an emptied field clears its
  value; the values are kept when the class changes away from a bond, and
  the screen then hides them.
- **Only an edit clears** *(closing act on U7, finding 1)*. The section
  starts on the stored values only while editing. On create and on the two
  conflict paths — "Vorhandenes aktualisieren" and "Online-Felder
  übernehmen", whose section starts blank over a security that may already
  carry master data — a blank field is no change, so resolving a duplicate
  never wipes a bond's coupon, maturity or denomination.

### The two-scales note *(W1 and W2)*

- **On the Overview** (W1): a **problem** data note at the top of the
  Overview panel, above the figures it concerns (`data-role=
  "two-scales-note"`): "**Auf zwei Skalen bepreist:** Kurse um 100 (zuletzt
  97,25 am <date>), gebuchter Preis je Stück um 1 (1 Buchung: 0,985 am
  <date>).
  Dann ist das Nominal als Stückzahl gebucht, und Wert, Gewinn und Gewicht
  sind hundertfach zu hoch; die Rendite (TTWROR) zeigt es nicht. Stückzahl
  gegen das Nominal der Abrechnung prüfen: Transaktionen" — the last word a
  link to the security's Transactions tab. With several such bookings: "(3
  Buchungen, zuletzt 0,985 am …)" — a booking is a buy or a priced inbound
  delivery (closing act on U7, finding 4, board
  `ux-review-2026-10-03/04-bond-repairs` B3). The figures stay as stored and
  the block
  shows the consequence (1.000.000,00 nominal for a purchase of 9.850,00);
  nothing is converted and no rescale is offered.
- **Where the total is read** (W2, UX-DR25): the seventh condition of Wealth
  → Holdings → *Datenqualität*, a problem note after the negative holdings
  (`data-role="dq-two-scales"`), naming each bond the valuation holds with
  "(Kurs 97,25 · Preis je Stück 0,985)" and linking each name to its
  Transactions tab, as the negative-holdings note does; the sentence asks
  for "Stückzahl ihrer Buchungen". The link's text is the name alone, so
  its underline ends at the name, and one space stands between two entries
  — "… 0,985) Ostsee …" — outside them, since an entry is an inline block
  whose own edge whitespace does not render *(closing act of PR α, UAT;
  both two-scales notes)*.
- **The reverse case** *(2026-10-06, issue 1068, plan D-15; board
  `mockups/ux-design-2026-10-04/02-money-notes`, pin 4)*: a problem note of
  its own right after it (`data-role="dq-two-scales-reverse"`): "Eine
  Anleihe ist auf zwei Skalen bepreist (Kurse um 1, gebuchter Preis je Stück
  um 100) und zählt hundertfach zu niedrig in den Summen. Ihre gespeicherten
  Kurse prüfen — ein Kurs um 1 ist kein Prozent vom Nennwert:", in the
  plural "2 Anleihen sind … und zählen …" as the forward note's. Each name
  links to its security's **Quotes** tab, with "(Kurs 0,981 · Preis je Stück
  98,4)" — the figures as `Format.exact` writes them, as in the forward
  note. Separate because both the consequence and the remedy point the
  other way: the quotes are on the wrong scale, not the booked quantity
  (one finding per note, UX-DR17). The rule: the latest stored quote is
  1/500 to 1/20 of a booked price per unit, the forward band inverted, and
  itself at most 5 (100 ÷ 20), so a percent quote beside a denomination
  booked per piece is not called "Kurse um 1". ~~The security's own
  Overview note (W1) states the forward direction only; a reverse finding
  renders nothing there yet (issue 1112, needs a board).~~ **Amended
  (issue 1112, Sprint 21, board `ux-design-2026-10-09/02-securities`, pick
  N7 A):** the security's Overview renders the reverse note in the W1 slot
  (`data-role="two-scales-reverse-note"`), W1's anatomy turned round:
  "**Auf zwei Skalen bepreist:** Kurse um 1 (zuletzt 0,981 am <date>),
  gebuchter Preis je Stück um 100 (1 Buchung: 98,4 am <date>). Dann zählen
  Wert, Gewinn und Gewicht hundertfach zu niedrig. Die gespeicherten Kurse
  prüfen — ein Kurs um 1 ist kein Prozent vom Nennwert: Kurse" — the last
  word a link to the Quotes tab (the forward note's goes to Transaktionen);
  with several bookings "(3 Buchungen, zuletzt 98,4 am …)".
- **The implausible-quote note on any security's Overview** *(issue 1112's
  widening of 2026-10-08, Sprint 21, board `ux-design-2026-10-09/02-securities`,
  pick N7 A)*: a **problem** note in the same W1 slot
  (`data-role="implausible-quote-note"`), for a held security the
  `implausible_quote` predicate names (`Catalog.DataQuality`), with the same
  anatomy — the bold lead, the facts, the consequence, the remedy, the
  links: "**Kurs passt nicht zu den Buchungen:** Verkauf 03.04.2026 zu 61,4
  USD · Kurs 02.04.2026: 618,9 USD, das 10,08-Fache (am Buchungstag unter
  der Hälfte oder über dem Doppelten des Preises je Stück). Wert oder
  Einstand dieser Position ist daher falsch. Die Kursquelle prüfen (Ticker,
  Börse), dann die Buchung: Kurse · Transaktionen". The entry is Wealth's
  (`dq-implausible-quote`), naming the latest booking outside the band;
  with more than one, "2 Buchungen, zuletzt: Verkauf …", as W1 counts its
  bookings. Kurse comes first, because the remedy checks the quote source
  first. The Quotes tab stays silent for a reader arriving from Wealth's
  entry: the entry already states the booking, the quote and the ratio, and
  the Overview carries the note one tap back.
- **W1 holds at most one of the three notes** — forward, reverse,
  implausible quote — since the implausible-quote guard leaves a security
  on two scales to that finding. The slot is one function of the Overview
  with one case per finding (`overview_finding_note/1`).
- **The "ohne Anlageklasse" badge** *(2026-10-06, issue 1068, board 02,
  pin 3)*: a named bond that shows no asset class — none stored, none
  inferred, as the list and the dialog show it — carries `badge
  badge--neutral` "ohne Anlageklasse" after its name, before the figures,
  in either note — the Overview's "ohne Bestand" anatomy — so the reader
  sees why a security the catalog does not call a bond is named. Every
  other word of the forward note is unchanged.
- **Silent** without a quote, when the scales agree, for an unclassed
  security with no bond master data, for a name the inference reads as a
  structured product, and for every security shown under another class,
  stored or inferred. A security is read as a bond when its effective class
  is `bond` or `government_bond`, or when it shows no class (none stored,
  none inferred) and carries a maturity date or a coupon (D-15). The rule: the latest stored quote is 20
  to 500 times a booked price per unit, a buy's or a priced inbound
  delivery's (ADR-0052 §4), or 1/500 to 1/20 of one (the reverse case).

### Settled here, from the board's stated doubts

- The linear approximation is (C + (100 − P) ÷ n) ÷ P, named in the basis
  line and the payload; the other common form is not shown.
- A trade-priced bond's yields use the valuation's price, the last own trade
  price, and say so; the guard compares the latest quote with each booked
  price per unit, so a mixed history is named by the bookings on the unit
  scale.
- ~~The reverse case (quotes near 1, bookings near 100) is not named; the
  guard keys on the effective asset class, so a bond the inference does not
  recognise escapes it (ADR-0052, Consequences).~~ **Amended 2026-10-06
  (issue 1068, plan D-15, ADR-0052's dated note):** the reverse case is
  named, in Wealth's `dq-two-scales-reverse` note; and the guard reads a
  security as a bond by its class **or**, while it shows no class (none
  stored, none inferred), by its maturity date or coupon, a bond named that
  way carrying the neutral "ohne Anlageklasse" badge. It still does not read
  an unclassed security with no master data, nor a certificate.
- ~~The dashboard's data-quality line does not count the finding: that line
  counts the catalog's hygiene sets, and the two scales are read where the
  total they inflate is read.~~ **Amended 2026-10-06 (issue 1068, plan
  D-15):** the line counts the bonds priced on two scales, both directions,
  at problem severity, linking to `/securities?dq=two_scales` (Components →
  Data quality). The count is catalog-wide on purpose: a sold-out, retired
  or benchmark bond's booked history — its past values and realized result
  — is as far off as a held one's total, and that is the alarm the line
  exists for.
- The six figures' cells stay as they are: "Bestand 100 Stück" and "Letzter
  Kurs 97,25 EUR" are not relabelled; the block and its basis line carry the
  convention.

## Amendment 2026-10-06 — Import preview: rows that fail alone, and the parser warnings as an attention note *(Sprint 19 board 09's conformance repairs, PR β B4; issues 1044 and 948)*

Board `mockups/ux-design-2026-10-04/09-import-correction`, part ②, a
before/after with nothing to pick, and its "Found while drawing" list for
the Imports page. Built in `PortfolixirWeb.ImportsLive`, the two parsers and
`Imports.PortfolioPerformance.row_error/1`.

- **New row-error reasons.** Each joins the parser warnings in the existing
  shape, "Row N: <reason> — row not imported", is counted in the "Warnings"
  card, and leaves the rest of the file to preview and import; the confirm
  never starts on the row. The "Row N" prefix is unchanged; **a CSV row is
  numbered as a spreadsheet shows it, the header being row 1** *(2026-10-08;
  issue 1128, Sprint 20 PR α A5; board
  `mockups/ux-design-2026-10-07/01-import-preview` ⑤)*, so the first booking
  is row 2. The number moves everywhere a CSV row is named — the parser
  warnings, the receiving side's "booked once, from that row", every list
  on the done page, the correction section and a split-off refund's note —
  and the anatomy nowhere. No content hash reads it. **A JSON row is an
  entry** *(2026-10-31; issue 1179, Sprint 21 γ7; board
  `mockups/ux-design-2026-10-09/07-imports` ⑥)*: a JSON export numbers its
  rows by their place in its `transactions` list, which no line of the file
  shows, so a JSON preview and its done page say "Entry N" / "Eintrag N"
  wherever they name a row — the parser warnings and the reason's own
  ending ("— entry not imported" / "— Eintrag nicht übernommen"), the
  correction table's first column ("Entry" / "Eintrag", 70 px at 980) and
  its phone rows, the dialog ("Entries 4, 15, 21" / "Einträge 4, 15, 21"),
  the refusal result, every done-page list ("Entry 7 (Tax refund)" /
  „Eintrag 7 (Steuererstattung)“) and the apply's error line, which now
  names a split-off refund by its row and kind, never by its internal id.
  A refund split off a JSON row stores the note "Auto-split tax refund from
  entry N" (new notes only; no hash reads it). A CSV keeps "Row N" /
  "Zeile N". No size changes but the column head.
  - **A row with no account to book on.** A CSV transfer row, a cash or a
    security transfer, the sending or the receiving side, with a blank
    `Gegenkonto`: "transfer without a counter account — row not imported" /
    "Umbuchung ohne Gegenkonto — Zeile nicht übernommen"; with a blank
    `Konto`: "transfer without an account — …" / "Umbuchung ohne Konto — …".
    One name in both is no row error: the apply skips that transfer and lists
    it under the internal transfers (ADR-0050 §5). A CSV *Kauf* or *Verkauf*
    with a blank `Gegenkonto`: "buy without a counter account — …" / "Kauf
    ohne Gegenkonto — …" (and "sell …" / "Verkauf …"). A JSON `CASH_TRANSFER`
    without `otherAccount`, or `SECURITY_TRANSFER` without `otherPortfolio`,
    takes the first sentence. Each names the file's column, which is what the
    operator finds in Portfolio Performance, never a ledger field; a
    receiving row gets the same sentence.
  - **A JSON row whose currency the catalog does not list**
    (`Catalog.Currencies.supported?/1`): "currency “EURO” is not supported —
    row not imported" / "Währung „EURO“ wird nicht unterstützt — Zeile nicht
    übernommen" for the booking's currency, and "security currency “XEU” is
    not supported — row not imported" / "Wertpapierwährung „XEU“ wird nicht
    unterstützt — Zeile nicht übernommen" on every row that names such a
    security. The value is quoted as the file wrote it, upper-cased; a value
    that is not a string is named as written ("42", "1.50", compact JSON for
    a nested one). It is cut at 40 characters, the cut marked "…", and a
    character the operator cannot see or that would break the line is
    spelled `[U+XXXX]`. An absent or blank currency keeps the import's
    default. A CSV row books in EUR and never meets this reason. The
    handbook names the list the reason refers to: the currencies the
    security dialog offers.
  - **A credit row whose own booking would be 0 or less (ADR-0053 A5,
    #1118)** *(2026-10-09; the α closing act, UAT persona and design critic;
    board `mockups/ux-design-2026-10-07/01-import-preview` ③)*: a credit
    whose cash, less the tax refund split off it, is 0 or less, which the
    apply would otherwise skip silently. The sentence is the board's: the
    kind and its cash cell with the figures, then what would remain, then
    "— row not imported", then the remedy as a sentence of its own. A sale
    reads "sell"/"Verkauf"; every other credit kind (a dividend, interest, a
    deposit, a tax refund, a received transfer) reads "booking"/"Buchung",
    so none is called a sale (the board's open point, "one sentence per
    kind or the sale only", answered as "transfer" serves both transfer
    kinds above; it flips by comment to a sentence per kind). The cash cell is named as the file names it
    (a CSV row's Gesamtpreis, a converter row's Betrag) and a JSON row's
    `amount` as the board names it, "Gesamtpreis". A CSV row's figures are
    quoted in the file's notation, its cash cell as written; a JSON row's
    are written to the cent in the reader's notation ("20.10" / "20,10"),
    the locale the sentence is translated in. "Steuererstattung" is the
    kind's name in the app, never PP's "Steuerrückerstattung".
    - Fresh, with a refund: "sell with Gesamtpreis 20,10 and a tax refund
      of 25,00: -4,90 would remain for the sale — row not imported. Book
      the sale by hand, and the refund as a tax refund of its own." /
      "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem
      Verkauf blieben -4,90 — Zeile nicht übernommen. Den Verkauf von Hand
      buchen, die Erstattung als eigene Steuererstattung."; for another
      credit: "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would
      remain for the booking — row not imported. Enter the booking by hand,
      and the refund as a tax refund of its own." / "Buchung mit Betrag
      1,00 und Steuererstattung 1,00: Der Buchung blieben 0,00 — Zeile
      nicht übernommen. Die Buchung von Hand erfassen, die Erstattung als
      eigene Steuererstattung."
    - Fresh, without a refund: "sell with Gesamtpreis -4,90: nothing would
      remain for the sale — row not imported. Book the sale by hand." /
      "Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts — Zeile
      nicht übernommen. Den Verkauf von Hand buchen."; for another credit:
      "booking with Gesamtpreis 0,00: nothing would remain for the booking —
      row not imported. Enter the booking by hand." / "Buchung mit
      Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile nicht übernommen.
      Die Buchung von Hand erfassen."
    - Already imported (the stored history holds the row's content hash, a
      live booking or one a merge retired; how such a booking is corrected
      is #1193), with a refund: "sell with Gesamtpreis 20,10 and a tax
      refund of 25,00: -4,90 would remain for the sale — already imported,
      and it cannot be corrected here. Do not book the sale again; see “A
      negative tax inside a row” in the product documentation." /
      "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem
      Verkauf blieben -4,90 — bereits importiert und hier nicht zu
      korrigieren. Den Verkauf nicht noch einmal buchen; siehe „Eine
      negative Steuer in einer Zeile“ in der Produktdokumentation."; for
      another credit: "booking with Betrag 1,00 and a tax refund of 1,00:
      0,00 would remain for the booking — already imported, and it cannot
      be corrected here. Do not enter the booking again; see “A negative
      tax inside a row” in the product documentation." / "Buchung mit
      Betrag 1,00 und Steuererstattung 1,00: Der Buchung blieben 0,00 —
      bereits importiert und hier nicht zu korrigieren. Die Buchung nicht
      noch einmal erfassen; siehe „Eine negative Steuer in einer Zeile“ in
      der Produktdokumentation."
    - Already imported, without a refund: "sell with Gesamtpreis -4,90:
      nothing would remain for the sale — already imported, and it cannot
      be corrected here. Do not book the sale again; see “A negative tax
      inside a row” in the product documentation." / "Verkauf mit
      Gesamtpreis -4,90: Dem Verkauf bliebe nichts — bereits importiert und
      hier nicht zu korrigieren. Den Verkauf nicht noch einmal buchen;
      siehe „Eine negative Steuer in einer Zeile“ in der
      Produktdokumentation."; for another credit: "booking with Gesamtpreis
      0,00: nothing would remain for the booking — already imported, and it
      cannot be corrected here. Do not enter the booking again; see “A
      negative tax inside a row” in the product documentation." / "Buchung
      mit Gesamtpreis 0,00: Der Buchung bliebe nichts — bereits importiert
      und hier nicht zu korrigieren. Die Buchung nicht noch einmal erfassen;
      siehe „Eine negative Steuer in einer Zeile“ in der
      Produktdokumentation."
  - **A refund or a fee refund the row cannot carry (ADR-0053 A8 and A9,
    #1188, #1177)** *(2026-10-31; Sprint 21 PR 1 α5; board
    `mockups/ux-design-2026-10-09/07-imports` ③, before/after)*: three
    reasons, each the board's sentence in the shape of A5's: the kind with
    its figure, why the row cannot carry it, then "— row not imported", then
    the remedy as a sentence of its own. Each counts in the "Warnings" card;
    the row's entries, a split-off refund included, leave the "Entries"
    card; the rest of the file previews and imports. One msgid per kind.
    A CSV row's figure is quoted in the file's notation; a JSON row's to the
    cent in the reader's.
    - A delivery or a security transfer with a negative tax unit (both
      parsers): "inbound delivery with a tax refund of 0,40: an inbound
      delivery moves no cash, so the refund would have no account — row not
      imported. Book the inbound delivery by hand without it; if money did
      move, book that as a tax refund of its own." / "Einlieferung mit
      Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, die
      Erstattung hätte kein Konto — Zeile nicht übernommen. Die
      Einlieferung ohne sie von Hand buchen; ist Geld geflossen, das als
      eigene Steuererstattung."; "outbound delivery" / "Auslieferung" and
      "security transfer" / "Wertpapierumbuchung" read the same.
    - A cash transfer with a negative tax unit (both parsers, either side):
      "transfer with a tax refund of 5,00: a transfer moves cash between
      two accounts, and a refund split off it would land on one side only
      — row not imported. Book the transfer by hand without it; if money
      did move, book that as a tax refund of its own." / "Umbuchung mit
      Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei
      Konten, eine abgespaltene Erstattung landete nur auf einer Seite —
      Zeile nicht übernommen. Die Umbuchung ohne sie von Hand buchen; ist
      Geld geflossen, das als eigene Steuererstattung."
    - A negative FEE unit (a JSON file only; a CSV's Gebühren keeps its
      Gesamtpreis check): the refunded fee, then the fees less it as
      Portfolio Performance nets them; a sale reads "sell"/"Verkauf", every
      other kind "booking"/"Buchung": "sell with a negative fee (-1,90): the
      import does not book a fee refund yet — row not imported. Book the
      sale by hand, with its fees less the refund (3,00)." / "Verkauf mit
      einer negativen Gebühr (-1,90): Eine Gebührenerstattung bucht der
      Import noch nicht — Zeile nicht übernommen. Den Verkauf von Hand
      buchen, mit den Gebühren abzüglich der Erstattung (3,00)."; "booking
      … Enter the booking by hand, …" / "Buchung … Die Buchung von Hand
      erfassen, …". It is named first, before the two above and A5's.
      **A refund larger than the fees** nets below zero, a fee the ledger
      refuses, so its remedy names what the drawer takes to book the
      Gesamtpreis without a fee *(review S1; amended 2026-10-31, #1188:
      the drawer has no cash field for a buy or sell in one currency)*. A
      purchase of 10 with FEE 1.00 and FEE -2.00 (net -1.00) and `amount`
      1,003.00: "booking with a negative fee (-2.00): the import does not
      book a fee refund yet — row not imported. Enter the booking by hand
      without a fee, at the price 100.30 (Gesamtpreis 1,003.00 ÷ 10)." /
      "… Die Buchung von Hand ohne Gebühr erfassen, zum Kurs 100,30
      (Gesamtpreis 1.003,00 ÷ 10)." ("Book the sale …" / "Den Verkauf …
      buchen"); across currencies "… without a fee, with the settlement
      amount 20.10 (the Gesamtpreis Portfolio Performance shows)." / "… ohne
      Gebühr …, mit dem Abrechnungsbetrag 20,10 (der Gesamtpreis, den
      Portfolio Performance zeigt)."; any other kind keeps "… at the cash
      Portfolio Performance shows, Gesamtpreis 20.10, without a fee."; a row
      that moves no cash reads "… Enter the booking by hand without a fee."
      / "… Die Buchung ohne Gebühr von Hand erfassen."
    - Already imported (a transfer stored under Sprint 20's reading, a
      booking stored with its fees summed): the reason, then "— already
      imported, and it cannot be corrected here. Do not book the transfer
      again; see “A negative tax inside a row” in the product
      documentation." / "— bereits importiert und hier nicht zu
      korrigieren. Die Umbuchung nicht noch einmal buchen; siehe „Eine
      negative Steuer in einer Zeile“ in der Produktdokumentation."; a fee
      refund names its fees as stored: "— already imported with fees of
      7,00, and it cannot be corrected here. …" / "— bereits importiert mit
      Gebühren von 7,00 und hier nicht zu korrigieren. …".
    - The board's "— Eintrag nicht übernommen" for a JSON row is #1179's
      wording (γ7) and lands with it; until then every reason ends "— row
      not imported" / "— Zeile nicht übernommen", as the others do.
- **A refused ticker is dropped with a warning naming its remedy**
  *(2026-10-28; security review 2026-10-12, H57; board
  `mockups/ux-design-2026-10-27/02-imports-mapping` ②, pick Q2 = B)*: one
  warning on the security's first row, "Sorrel Bay Foods AG: the ticker in
  the file is not a valid ticker symbol and is not adopted; the security is
  created without a ticker. Record the ticker on the security afterwards." /
  "… Der Ticker aus der Datei ist kein gültiges Ticker-Symbol und wird nicht
  übernommen; das Wertpapier wird ohne Ticker angelegt. Den Ticker danach am
  Wertpapier erfassen."; every row imports.
- **The parser warnings are ONE `attention` data note** (UX-DR17), no longer
  the accent banner UX-DR17 retired. It keeps `#parser-warnings-box`, sits
  where the box sat (after the counts by kind, before the mapping form), and
  takes its severity word and glyph from `AppShell.data_note`. Its body is
  the head line — the `<h3>` "Parser warnings" with the copy button
  `#copy-parser-warnings` at its end — and the rows as a `<pre>` that keeps
  its own scroller (12rem, UX-DR15), in the note's colour, the
  `.data-note__body .mono` precedent. The note is a region labelled by its
  heading and carries no live-region role (Components → data-note,
  announcement); its `<pre>` takes `tabindex="0"` and the shared focus ring,
  so a keyboard reaches the scroller. The "Warnings" stat card is unchanged.
  **Under 560 px the note wraps** *(2026-10-08; issue 1140, Sprint 20 PR α
  A5; board `mockups/ux-design-2026-10-07/01-import-preview` ④, rule ①)*:
  the glyph and the word form a heading row, and the body — the head line
  with its copy button, then the rows — takes the note's full width (at
  390 px the row list grows from about 243 to 332 px, and three warnings fit
  the 12rem scroller). Above 560 px nothing changes. **A data note that
  carries a list or a remedy wraps the same way on a phone, through ONE
  selector list** in `app.css`'s 560 px block, never a copy per note:
  `[data-role="parser-warnings"]`, `#import-correction .data-note`,
  `[data-role="mapping-unseen-name"]` and `[data-role="mapping-ambiguous"]`
  get `flex-wrap: wrap`, and their `.data-note__body` gets
  `flex-basis: 100%`. A further note of that kind joins the list.
- **The German preview heading reads "Vorschau".** "Übersicht" is the
  Overview's name.
- **An insert rejection names the field's label, never its key**, with the
  message in the page's language through the `errors` domain: "Creating the
  security failed: ISIN has already been taken", "Row 3: Exchange rate is
  required for a cross-currency settlement". The labels are one map,
  `PortfolixirWeb.FieldLabel`, shared with the booking drawer, covering every
  field of the schemas the apply writes (the counter fields read "Counter
  account" / "Gegenkonto" and "Counter depot" / "Gegendepot"); an unknown key
  falls back to the key. Both pages state a refused changeset one way,
  `FieldLabel.changeset_message/1`: "<label> <message>" per field, the
  messages of one field joined by ", ", the fields by "; ". The ledger's
  refusals an import can reach carry German in the `errors` domain, and one
  that names another field ("must differ from …") names it by its label.
- **The leftover-configuration list is an attention data note too**
  *(repaired 2026-10-31; issue 1130, Sprint 21 γ7; board
  `mockups/ux-design-2026-10-09/07-imports` ⑤, before/after)*.
  `#import-unmatched-config` (`data-role="unmatched-config"`, the id kept) is
  ONE `AppShell.data_note` at `:attention`: the severity word and glyph,
  then the body, which stretches (`flex: 1 1 auto`, a grid with
  `--space-2` gaps): the `<h3>` "Configured securities this import does not
  touch" (13 px, the note's colour), the remedy sentence, and the list, in
  the text colour because it is data, each security a link to its page
  (`/securities/<id>`) with its ISIN after a middle dot. The note stands
  `--space-4` clear of its neighbours. Under 560 px it joins the ONE
  selector list of notes that carry a list (the body under the glyph and
  the word, at the note's full width). The strings are unchanged.
  `.import-warning-box` has left `app.css`: no surface wears the retired
  accent banner any more.

## Amendment 2026-10-06 — The logo dialog for a logo whose file is gone *(Sprint 19 PR β, B2, issue 933; board `mockups/ux-design-2026-10-04/07b-logo-dialog-missing-file`, before / after)*

A stored logo whose file the start-up check found gone is marked
(`logo_file_missing`), never cleared; its row draws the monogram or the flag
`security_logo/1` draws for a security with no logo (board 07.6). The
Manage-logo dialog (`securities/logo_override_dialog.ex`) the row menu opens
had no words for that state. Built as drawn; no `app.css` rule changes.

- **A status sentence of its own**, first in the dialog's `cond`, whatever
  the lock: "The stored logo file is missing. Set it again from an image URL,
  or remove the logo." (de "Die gespeicherte Logodatei fehlt. Über eine
  Bild-URL erneut setzen oder das Logo entfernen."). A statement of fact plus
  the remedy, naming the dialog's own controls (Voice and Tone). It is
  neither "A manual logo is set …", which the stored path alone used to
  answer, nor "This security is set to have no logo.", the operator's
  deliberate choice, nor "No logo found yet.", which reads as never having
  had one.
- **"Remove logo" stays enabled** for a marked row, locked or not: removing
  turns a lost logo into the deliberate "no logo" choice without an upload
  first, behind the confirmation it always had. It is disabled only on that
  choice itself (no path, locked), where nothing is left to remove.
- **The image-URL field is never prefilled.** A stored logo's path is local
  (`/security_logos/<id>.<ext>`), never the URL the image came from, and the
  field's `type="url"` refuses it on save; the field starts empty in every
  state, its placeholder showing the shape it takes.

## Amendment 2026-10-29 — The logo dialog: an upload instead of an image URL *(Sprint 21 Lane S, S3, security review 2026-10-12 H38; board `mockups/ux-design-2026-10-27/01-logo-upload`, before / after)*

The Manage-logo dialog (`securities/logo_override_dialog.ex`) sets a manual
logo from an image file the operator's browser uploads; the image-URL form
and its "Save URL" are gone, so nothing typed into the page makes the server
fetch an address. "Search again" (discovery under the outbound policy) and
"Remove logo" are unchanged. This supersedes the 2026-10-06 amendment's
image-URL bullet and its status sentence.

- **Anatomy, in the URL form's slot** (`#logo-upload-form`,
  `.logo-override__form`, one column, `--space-2` between parts): the label
  "Image file" (`.logo-override__label`); the chooser "Choose image…", the
  label of the visually hidden `live_file_input`, drawn as the outline
  button (`.logo-override__choose`, a focus ring while the input has focus);
  the chosen file's row; the field error; the basis line (`.hint`); "Save
  logo" (`.button-primary`).
- **Three states.** *Nothing chosen:* "Save logo" disabled. *A file chosen:*
  its `live_img_preview` at the detail header's logo size
  (`.security-logo--lg`, 40 px, on the logo plate), the file name (600,
  wrapping anywhere) over its size (muted, tabular), and an × ("Remove the
  selection", `aria-label` and `title`) that cancels the entry; "Save logo"
  enabled. The answer is the page's result "Logo updated", and the dialog
  closes. *A file refused:* the image glyph on the initial plate in the
  preview's place, and a `.field-error` under the chosen file
  (`#logo-upload-error`), the input `aria-invalid` and described by it
  (UX-DR13); "Save logo" disabled until the file is removed or replaced.
- **The refusal's words** are the Imports upload's ("File too large.",
  "File type not accepted.", "Only one file at a time."); a file whose bytes
  are not the image its type names is refused by the store after the upload
  and stays chosen, with "The file is not a readable image." under it. A
  store fault that is not the file's reads "Could not save the logo." in the
  same place.
- **Dropping a file on the form** chooses it too (`phx-drop-target`), with
  no zone drawn: the dialog is small, and a phone has nothing to drop.
- **The basis line** names what is accepted and the lock: "PNG, JPEG or
  WebP, at most 256 KB. The image is stored on this instance; discovery does
  not overwrite it." The accept list and the size are `LogoStore`'s own
  (`upload_accept/0`, `upload_max_bytes/0`), which `allow_upload/3` reads,
  so the browser and the store refuse the same files.
- **The file-missing sentence** names the upload: "The stored logo file is
  missing. Upload the image again, or remove the logo." (de "Die
  gespeicherte Logodatei fehlt. Das Bild erneut hochladen oder das Logo
  entfernen.").
- **The source is a word** (found while drawing 1, Voice and Tone): a logo
  discovery stored reads "Current logo source: found automatically"
  (de "Aktuelle Logo-Quelle: automatisch gefunden") for every adapter; the
  stored adapter name never reaches the sentence, and a meta-test keeps it
  so. A manual logo, uploaded here or set over the API, is always locked and
  reads "A manual logo is set (discovery will not overwrite it)." as before;
  the label "manually uploaded" exists for a manual source without the lock,
  which no current write leaves, so the sentence never prints the raw value.
- **The API keeps its URL path** (`PUT /api/v1/securities/:id/logo`, under
  the outbound policy): the upload is a screen path the API does not offer,
  as the coverage rule allows; a manual logo as bytes over the API and MCP
  is on the idea list.

## Amendment 2026-10-07 — Copy and dialog states *(Sprint 19 pick J8 = A, PR γ U6; issues 1090, 1074, 1066, 1072, 944, 945)*

Board `mockups/ux-design-2026-10-04/08-copy-dialogs` (the design pass's
Part 8): before/after for the copy, one pick, J8, taken as recommended (A).
Each part names what was built. The history subtitle (board 03) and "1
units" (board 04) are other stories'.

### The words a newcomer misread *(issue 1090, and issue 1074's drawer half)*

- **The Positions basis line is about the rows** (①): "Eine Zeile je Depot
  und Wertpapier, bewertet zum zuletzt gespeicherten Kurs." (English "One
  row per depot and security, valued at the latest stored price.";
  `data-role="positions-basis"`). It used to explain the API's holdings
  projection, which a newcomer read as a sentence about the table. That
  the table is the API's own projection stays true and is said where it
  helps: the API guide and the column picker's grouping.
- **The theme menu is "Erscheinungsbild"** in German (②): its summary's
  `title`, its hidden label and its group's `aria-label`; English keeps
  "Theme". The msgid stays "Theme".
- **The wealth card says the period in words** (③): "+4,2 % seit
  Jahresbeginn" (English "year to date"), under a msgid of its own. The card
  is one link and cannot hold an ⓘ, so the label has to carry the meaning.
  "YTD" stays the period token of the range controls (Period control above).
  The card's pending state with a prior value (`data-role="overview-stale"`)
  follows it: its label and its "Letzter Stand: … % seit Jahresbeginn — …"
  sentence.
- **"Liquiditätsrolle" and "Buckets" are defined where they head their
  columns** (④). Each head on Accounts & depots carries an inline ⓘ
  (`.metric-tooltip--inline`, a `<details>` whose summary is labelled
  "Zur Liquiditätsrolle" / "Zu den Buckets") with one sentence each:
  "Liquiditätsrolle — wie ein Verrechnungskonto zählt: Verfügbares Cash
  geht in die Cashquote ein, Reserve und Kreditlinie nicht." and "Buckets —
  Tags für Depots und Verrechnungskonten. Eine Ansicht wählt Buckets aus
  und grenzt jede Kennzahl auf deren Konten ein; ein Konto kann mehreren
  angehören." The head keeps its ⓘ beside the word (`th.accounts-term-head`,
  `white-space: nowrap`); the panel opens upward over the page head, and
  the Buckets panel, right of centre, grows leftward
  (`.metric-tooltip--end`) so it stays inside a 768 px page. **Under 640 px**
  (since Sprint 21's N15 = A, in the card wherever the table's wrapper is
  narrower than 840 px) the head is hidden, so the same ⓘ rides in the rows
  (`.accounts-term-info--phone`, hidden beside the head): the role's beside
  each cash account's role control, the Buckets' after each chip group's
  scope line, which became a `<div>` to hold it (since N16 = A, beside the
  card's own "Buckets" label that opens the chip group). There the panel is
  anchored to its cell and takes the card's width: an ⓘ two thirds across
  a 390 px card had no room for an 18rem panel on either side. The head's
  own two ⓘ take `display: none` there: the head is only visually hidden,
  and they stayed in the tab order as two stops nobody could see (the
  review of U5); the rows' copies serve the phone.
- **The contribution phone row names the side of the flow** (⑤): "Abfluss
  aus der Position 1.420,00" / "Zufluss in die Position 2.000,00" (English
  "outflow from the position …" / "inflow into the position …"). The flow
  is the position's own, the formula's "Zu-/Abflüsse"; said bare,
  "Abfluss" beside a gain read as money leaving the portfolio. Board 02's
  phone rows take the same words.
- **The delete dialog's journal sentence** (⑥): "Das Audit-Journal hält
  die Löschung mit allen Werten fest; wiederherstellen lässt sich die
  Buchung nicht.", and the split's four sentences take the same verb ("…
  hält die Löschung des Splits / beider Zeilen / seiner Zeile / aller n
  Zeilen fest"); amended in place above (Deleting a booking → The dialog;
  A split, deleted whole).
- **The buy/sell drawer's sub line** (⑦, issue 1074): "Korrigiert die
  Buchung an Ort und Stelle; die abgeleiteten Bestände folgen, und das
  Journal hält die Änderung fest." — the H2b rule ("the journal records the
  change", never "journalisiert", R10d), which the notes-only drawer has
  followed since Sprint 18. **Found while drawing, fixed with it:** the
  rule rename note ("… das Journal hält die Änderung fest, und der
  bisherige Name bleibt dort lesbar.") and the two merge confirmations
  ("… das Journal hält jede geänderte Buchung / Zeile fest.") say it the
  same way. No German string says "journalisiert" any more, and no English
  one says "journaled": the security delete confirmation, the last that
  did, says "each recorded in the journal" (de "jeweils im Journal
  festgehalten"; amended in place under Deleting a security). The
  microcopy-voice invariant reads both.
- **Found while drawing, fixed here:** the German strings that addressed
  the reader as "du" in the middle of a sentence ("— wähle einen",
  "Aktualisiere die Seite und versuche es erneut", "korrigiere die Buchung
  in der Quelle und importiere erneut", "gib den Text ohne sie neu ein",
  and the rest) take the house infinitive ("— einen wählen", "Die Seite neu
  laden und erneut versuchen", "den Text ohne sie neu eingeben"); the
  microcopy-voice invariant now reads the whole sentence, not its first
  word, and both catalogs. The row menu's German "Logo verwalten…" keeps
  the ellipsis of "Manage logo…": the item opens a dialog.

### The split wizard under a conflicting ratio *(J8 = A, issue 1066)*

- **When.** "Record split" with a different ratio already booked for the
  security on the same day: the warning `conflicting_split_ratio` stands,
  and booking is refused while it does (A8 above).
- **The two "after" cells are the not-computable dash.** "Stückzahl danach
  (zum Stichtag)" and "Resultierende Position (heute)" read "—" in the muted
  voice
  (`#split-wizard-preview td.split-na`, {colors.text-muted}, still `.num`),
  the value slot's dash with its reason (UX-DR7): they would print the
  refused ratio alone beside the refused ratio stacked on the booked one —
  two worlds the refusal never lets happen (a booked 1:2 and a previewed
  4:1 read 120 beside 60, where what stands is 15). "Stückzahl vorher"
  keeps its figure; `Splits.preview_split/1` is unchanged, the screen only
  stops printing what it computed.
- **The reason sits outside the table**, because on a phone the table
  scrolls sideways: the warning gains "…, und die Vorschau zeigt keine
  Stückzahl danach." (English "…, and the preview shows no quantity after
  it."), and the fallback sentence, for a booked split the wizard cannot
  name, says the same.
- **A screen reader reads the reason, not the dash** (UX-DR7; the review
  of U6): the dash is `aria-hidden`, and beside it a `.visually-hidden`
  sentence reads "keine Stückzahl danach: an diesem Tag ist ein anderes
  Verhältnis gebucht" (English "no quantity after: a different ratio is
  booked on this day") — the shape of the trades table's p.a. cell. The
  picture is unchanged.
- **Not built (J8 B):** the figures with a "würde abgelehnt" badge. The
  contradicting numbers would have stayed on screen.

### The security dialog's vanished conflict row *(issue 1072, H8.6)*

- **When.** The new-security dialog found a listing that matches an
  existing security ("This security already exists"), and that security
  was deleted or merged away (the API, MCP, another tab) before **Merge
  online fields** or **Update existing** was pressed.
- **Both buttons answer it with H8.6**: the dialog closes, the list
  reloads, and the page's result slot carries the note, focused and
  brought into view — "„Arbolia Inc.“ wurde inzwischen gelöscht; die Liste
  ist neu geladen." or "„Arbolia Inc.“ wurde inzwischen in Arbolia Holdings
  Inc. zusammengeführt; die Liste ist neu geladen.", the survivor a link in
  `<bdi>`. The name is the stale list's; a match created after the list
  loaded is named by the dialog's own record, so the closed dialog is never
  silent.
- **What it replaces.** "Merge online fields" put the bare `:not_found`
  into the dialog's errors, the render read it as a map, and the LiveView
  crashed and remounted silently, losing the search; "Update existing"
  answered with the edit dialog's in-dialog alert. The **edit** dialog's own
  alert for a record deleted meanwhile (E25 S6, F49) stays: there the
  operator is editing that record, not choosing between two.

### Retired subjects in the Risk findings *(issue 944)*

The findings' name map covers every security subject of a rule in force,
read from the stored rows: a rule on a security retired since reads its
name — "Gewicht · <bdi>Nordwind Industrie AG</bdi> · Obergrenze · Warnung"
— where its words fell back to "Wertpapier". The name sits in `<bdi>` like
every stored name in the words; a retired security that shares its name
with an active one is told apart by its ISIN, as everywhere else
(`SecurityNames`), and so is the active twin in its own rules' words: every
label comes from one set of tags over the active securities and the
retired subjects together, never the choices' labels, which count the
active ones alone (the review of U6). The new-rule choices still leave
retired securities out.
A subject deleted since still falls back to the type word. The API and MCP
findings carry `security_id`, which resolves a retired security as any
other; they are unchanged.

### Plan refusals name their row *(issue 945)*

- **The row first, then the rule.** The plan editor's precision and 0–100 %
  refusals name the refused input in the editor's own words: "Soll von
  „Aktien Welt“: höchstens vier Nachkommastellen in Prozent", "Positionsziel
  von „Nordwind Industrie AG“ unter „Aktien Europa“: …", "Cash-Ziel: …";
  the range refusal ends "…: muss zwischen 0 und 100 % liegen". English:
  "Target of “…”: at most four decimal places in percent", "Position target
  of “…” under “…”: …", "Cash target: …", "…: must lie between 0 and 100 %".
  Stored names sit in `<bdi>` (H8.8). The row is read off the refused
  changeset; position rows are written before the category rows that
  follow their sum, so a refused position names itself rather than its
  category's sum. Nothing is written, not even a valid row saved in the
  same batch.
- **The inputs take `step="any"` and carry no `min` or `max`** (found while
  drawing; the range half from the review of U6): with `step="0.1"` the
  browser refused "8,12" before it was ever sent, so two-decimal targets,
  which the store keeps, could not be typed, and with `max="100"` it
  answered "150" with its own "Value must be less than or equal to 100."
  (and `min="0"` a negative the same way) — in both cases the server's
  refusal naming the row was the one the operator never met. The store
  decides: 0–100 %, four decimal places in percent.
- **The answer comes to the operator** *(amended 2026-10-07, the closing act
  of PR γ, the design critic's first finding; made with the floor's second
  pass, which gave the page its result slot)*: the refusal lands in the
  page's result slot (`#classifications-result`, the inline result of issue
  1064) at the top of the page, and with `step="any"` the browser's own
  bubble beside the input was gone, so after "Plan speichern" the refusal
  stood some 500 px above the window (−499 px at 1200 × 800, −556 px at
  390), the focus stayed on the button and no input said it was refused.
  The slot is now `focusable`, and ~~every plan write that answers — "Plan
  anlegen", "Plan speichern", "Plan löschen", a refusal or a success, the
  refusal of a write under a view deleted meanwhile included —~~ a plan
  write's refusal ("Plan anlegen", "Plan speichern", "Plan löschen", a write
  under a view deleted meanwhile included) asks the page to bring it into
  view and focus it (`focus-into-view`, Securities' issue 920 path): it stops
  below the sticky top bar
  (`scroll-margin-top`) and draws the accent ring under the keyboard. The
  input the refusal names (a category, a position or the cash target)
  carries `aria-invalid="true"` and `aria-describedby` the slot's problem
  region, so it takes the invalid border and a screen reader reads the
  refusal on returning to it; the next answer clears the mark. A form
  submit's reply gives the focus back to the submit button after its
  events, so the page's listener moves it in the next task. *Amended
  2026-10-07 (cascade layer 2 of the closing act):* a success no longer
  moves the page — a valid save threw the operator to the top (scrolled
  505 → 0 px at 390 px, 515 → 0 at 1200 px); "Plan gespeichert" shows in the
  slot's status region, which announces it, and the page and the focus stay
  where they are. Switching the plan version or copying another view's plan
  in clears the refused mark, which had stayed on the other version's valid
  input. Dismissing a result gives the focus back where the operator was
  editing — the input the refusal named, else the plan editor's heading
  (`#soll-editor-heading`), else, on a tree with no editor, the tree's own
  (`#classification-heading`); both headings take `tabindex="-1"`, stop below
  the sticky top bar and draw the house ring. Before, the dismissed note
  took the focus with it to `<body>`; that case on every other page stays
  issue 1166.
- The API and MCP writes are out of scope (issue 945's statement): their
  422 still names the field, not the row.

## Amendment 2026-10-07 — Displayed dates and the chart axes *(Sprint 19 pick J5 = A, PR γ U3; issues 1061, 1087's Wealth half, 1088)*

Board `mockups/ux-design-2026-10-04/05-dates-charts` (the design pass's
Part 5): three before/after repairs and one pick, J5, taken as recommended
(A). UX-DR19 as amended on 2026-10-03 already said it; this amendment
records it as built and rewrites the sentences of this file that still
prescribed ISO for a date the page only shows (found while drawing 2).

### Every displayed date goes through `Format` *(issues 1061, 1087; found while drawing 3 and 4)*

- **The rule.** A date the page shows reads the page's language through
  `Format.date/2`: DD.MM.YYYY in German, ISO in English. **ISO stays where a
  date is entered or exchanged:** `<time datetime>`, input values and form
  parameters (the custom range's pair, the ISIN-change field, the release
  range, the booking drawer's date and its disabled fact), `phx-value-*` and
  `data-*` attributes, the chart hook's JSON, URL parameters (`since=`), the
  API, MCP, a name the app stores ("PP Import 2026-10-07") and files.
- **Two forms join it.** `Format.month/2` is the month of a date known only
  to its month: "10.2026" in German, "2026-10" in English — the Termine
  tab's month events and the per-month rows of Wealth's performance table.
  `Format.utc_instant/2` is a compute instant to the minute: "04.10.2026
  00:09 UTC" / "2026-10-04 00:09 UTC" — the basis line under Wealth's chart
  ("04.10.2025 – 04.10.2026 · berechnet 04.10.2026 00:09 UTC") and the
  superseded-series sentence, which had mixed `Format.date` with ISO.
- **A custom range is named one way wherever the period is** (the U3
  review): the range's chip, the KPI heads, the badge over the chart and
  the contribution table's scope read "<from> – <to>" through one helper.
- **The changed-since note says a day in the page's language** ("Geändert
  seit 30.09.2026 (UTC)" on Transactions and Securities, from a chip or a
  `?since=<day>` link); a full instant an agent's link carries is said as
  given.
- **Where it was ISO before.** The security detail: the head ("Letzter
  112,40 (30.09.2026)"), the Overview's latest price, its lineage clauses
  (the former ISIN's "bis …" and the merge link), the valuation status, the
  Transactions tab, the Quotes table and its phone rows, the manual-quotes
  note, the custom-range chip, every metric cell's window, the Termine tab
  (a day, a window, a month, "Zuletzt geprüft …"), the bond strip (maturity,
  issue, "fällig seit …", "Jahre ab …", the yield's quote day) and its
  two-scales note. The securities list's date column. Both merge previews:
  "angelegt …", the basis sentence, the pair tables and their phone lines,
  the quote collisions, the event twins, the restated set balances and
  every refusal and remedy sentence. The release dialog's chips. Wealth:
  the stale-quote and suspect-dates notes, the basis line, the custom range's
  chip, the per-month table rows, a benchmark's covered window ("ab …") and
  the unit hint's "zum Kurs vom …". The import result lists (a skipped row's
  description, an internal transfer, a booking behind a restated set
  balance), the same-named accounts' "angelegt …" tag, the sell form's lot
  preview, the settlement hint, the income year's payments table and the
  snapshot list and comparison table.
- **A date in running text no longer breaks at a hyphen in German**, which
  has none (found while drawing 4). English keeps ISO: inside a note the
  `<time>` stays whole (`.data-note__body time { white-space: nowrap }`) and
  the settlement hint keeps its non-breaking hyphens.
- **A test keeps it swept.** `test/invariants/displayed_dates_test.exs`
  reads the web layer's source (the API directory left out): a template
  that renders `Date.to_iso8601`, `DateTime.to_iso8601`,
  `NaiveDateTime.to_iso8601`, `Date.to_string` or a `Calendar.strftime` with
  an ISO date format outside a `datetime`, `value`, `href`, `navigate`,
  `patch`, `phx-value-*` or `data-*` attribute fails, and so does a function
  that builds one unless it is on the test's allow-list, each entry with its
  reason; the allow-listed functions are one-line helpers that only build
  a machine's value. A date interpolated raw (`<%= row.date %>`) the scan
  cannot see, so one LiveView test reads the main German pages in their
  event states — a custom range on Wealth, a since chip, every detail tab,
  the accounts merge previews — and finds no `YYYY-MM-DD` in their visible
  text.
- **The chart's tooltip and marker titles follow the rule too** *(issue
  1163, Sprint 21, board `ux-design-2026-10-09/02-securities` ⑥; this
  bullet was the rule's one known exception)*: they read the page's
  language from display strings the server sends, and the raw values stay
  for the zoom. A payload point is `[iso, display value, x, y, display
  date]`: the ISO date stays first, because the zoom sends it back as the
  custom range; the display value is a caller's `label` where one is given
  (Wealth's and the snapshots' charts), else the percent view's signed
  percent against the first close ("+10,4%"), else the close through
  `Format.decimal(close, 2)` with the chart's currency ("41,40 USD"); the
  display date goes through
  `Format.date` in the shared payload, so all three charts get it. A trade
  keeps its raw quantity and price and carries `label`, "Kauf 12 zu 41,12
  USD" (the kind's label, the quantity as stored, the price by the
  history's stored-figure rule R10c, the booking's currency); the marker's
  title reads "Kauf am 15.05.2026 zu 41,12 USD". The hook prints these
  strings through `textContent` (#770) and appends nothing — the display
  value carries its currency where one belongs, so a label that names it
  (Wealth's "… 83.281,47 EUR") reads it once — and knows no locale.

### The chart axes *(issue 1088; pick J5 A)*

- **The labels read the page's language.** The two dates through
  `Format.date`; the values through `Format.decimal`, grouped, with the
  places of before (none from 1 000, two from 1, four below): "12.500",
  "112,40"; a percent axis as the house's signed percent, the sign and "%"
  glued on: "+10,4%", "-0,8%", and "0,0%" for a tick that reads zero. A
  marker's title names its date the same way.
- **{typography.chart-axis} is 9 CSS px at every chart width** (rule ②).
  The labels sit in the 960-unit viewBox that scales to its frame, so the
  9 units rendered 3.2 px on a 390 px phone and 10.7 px on a 1440 desktop.
  The `ChartCrosshair` hook measures the viewBox units per CSS pixel on the
  svg — the larger of the two ratios, as the `meet` viewBox scales by the
  narrower fit — and writes it to `--chart-upx` on `.chart-frame`, kept
  current by a ResizeObserver and put back after every patch;
  `.security-chart .chart-axis-labels text` multiplies 9 px by it, from
  `--chart-upx: 1` declared on the frame. Without script there is no
  measure and no flag (next point): the label renders as it did before this
  story, 9 viewBox units in the gutter — 3.2 px on a 390 px phone.
  **The cost, stated on the plan:** a 1440 desktop's labels go from 10.7 to
  9 px ("J5 A with a floor" was not asked for).
- **The values sit inside the plot on a narrow chart, or when a value is
  wider than the gutter** (rule ③; settled by the U3 review). The hook
  decides, after it writes the scale: it flags the frame
  `data-axis-inside` when the chart is at most 760 px wide, or when the
  widest value is wider than its gutter — the value's x (50 viewBox units)
  over `--chart-upx`, in CSS pixels — and removes the flag otherwise. A
  fixed width alone was not enough: at 9 px a value of seven digits
  ("1.544.042") or a four-digit percent ("+1.234,5%") is wider than the
  gutter of a 906 px chart and lost its first digits or its sign at the
  svg's edge. The hook measures the chart, so the rule follows the chart's
  width — the detail pane, the fullscreen detail and Wealth differ at one
  window width — not the window's. Under the flag the five values
  (`.chart-axis-y`) are start-anchored inside the plot, sitting 3 px above
  their grid line, the top one (`.is-top`) centred on it, over a halo in
  `--color-bg` (`paint-order: stroke`, a 3 px stroke), because
  the 56-unit gutter is 20 px at 390 and "+10,4%" is about 32. The two
  dates (`.chart-axis-x`) stay under the plot. The label group follows the
  area, the line and the markers in the markup, so the halo paints over
  them; in the gutter the order changes nothing.
  *Amended 2026-10-07 (the closing act's design critic, judgement (b)):*
  the halo was `--color-chart-surface`, as board 05's frame A drew it, and
  this sentence deviates from the board on purpose. A halo should be the
  colour it sits on: `.chart-frame` is painted `--color-bg`, so a
  chart-surface halo drew a rim of its own around every value — white on
  the light frame, a lighter one on the dark — where it should only
  have cut the line and the fill away. The buy/sell markers' halo (issue
  645, `.tx-marker`) had the same mismatch and takes the same token.
  `css_chart_axis_test.exs` holds both halos to the frame's background.
- **The export keeps them** *(added 2026-10-07, the closing act's edge-case
  finding 1)*. The SVG and PNG export bakes the computed styles into the
  file, and its list (`_CHART_EXPORT_PROPS`) had none of rule ③'s
  `paint-order`, `text-anchor`, `dominant-baseline` and `transform`: from a
  chart with the values inside the plot the halo painted over the glyphs
  and the values fell back to end-anchoring in the gutter, off the file's
  edge — at 390 and 768 px none of the five survived. The four are on the
  list now, and while the styles are baked in the frame carries the
  export's own `--chart-upx`, measured as the hook measures it for the
  file's width and height, then gets its own back: exported from 390 px, a
  label was 24.7 viewBox units, 16.5 px in the 640 px file; now it is 9 px.
  The file is
  painted the frame's colour, the ground the halos match; the body's colour
  it named was transparent under the page's gradient. Measured in Chromium
  at 390, 768 and 1200 px, light and dark: all five values in the file,
  inked, inside its edges.
- **The empty chart's sentence follows rule ②** *(added 2026-10-07, the
  closing act's edge-case finding 5)*: "Noch keine Kurshistorie." is
  `calc(13px * var(--chart-upx, 1))`, 13 CSS px at every chart width; it
  was 13 viewBox units, about 5 px tall at 390. The hook writes the scale
  for an empty chart too.
- "Daten als Tabelle" stays the fallback that lets 9 px stand
  (Accessibility Floor → Charts).

### Found while drawing

1. **Filed, not here:** the phone chart rule (16:9 under 720 px) is
   overridden by the later global `.chart-frame` (3:1), so phone charts are
   about 113 px tall; fixing the order needs its own board.
2. **Fixed:** of the eight sentences of this file that prescribed ISO for
   display, seven are rewritten in place, each with this date — the
   native-control token, Native controls, the Do's and Don'ts row, the
   quote phone row (twice), the data note's `<time>` rule and the bond
   strip's maturity; the eighth, the Trades tab's "Kept as built", U2
   struck with issue 1060. Two sentences the Part did not list are amended
   too: the settlement hint's ISO date in running text, and the custom
   range's `date-fields` token.
3. **Fixed** by the sweep above: the ISO displays outside both issues'
   lists.
4. **Fixed** by the same sweep: a German date has no hyphen to break at.

## Amendment 2026-10-07 — The touch, focus and colour floor, second pass *(Sprint 19 picks J7 = A and J7.2 = A, PR γ U5; issues 1062, 1064, 1069, 1071, 1085, 1067)*

Board `mockups/ux-design-2026-10-04/07-floor` (the design pass's Part 7):
before/after with two picks, both taken as recommended (A). Built under the
real `@media (pointer: coarse)`, which the board's `.as-coarse` frames could
only simulate, and measured in Chromium with touch emulation at 390, 768 and
1200 px. `test/invariants/css_floor_second_pass_test.exs` pins the rules;
`test/portfolixir_web/live/floor_second_pass_live_test.exs` the markup.
Issue 933, on the same board, shipped with PR β (Amendment 2026-10-06 — The
logo dialog for a logo whose file is gone; the last part below).

### Row menus and range buttons *(issue 1062, rules ① and ②)*

- **A row-menu item is a 44 px target under a coarse pointer.** Above
  720 px the menu stays a popover, and a tablet met the base button's 34 px
  items; `.row-context-menu__item` takes `min-height: 44px` there. Under
  720 px the sheet's items are 50 px already; with a mouse nothing changes.
  The class serves every row menu, so all of them take it. Measured on the
  securities row menu: 34.2 → 44 px per item, the menu 386 → 494 px tall.
- **The menu stays within the viewport** (the review of U5): on a phone in
  landscape the 494 px menu ran off the screen. It is at most the viewport
  less 16 px tall (`max-height: calc(100dvh - 16px)`, with a `100vh`
  fallback) and scrolls inside (`overflow-y: auto`; its 4 px padding still
  holds the items' focus ring, and the items keep their 44 px,
  `flex-shrink: 0`). The positioning hook opens it below its kebab when it
  fits there, above when it fits there, and otherwise on the roomier side
  with its height capped to that room, so it never covers the kebab that
  opened it (before, it clamped to the viewport's top over the kebab).
  Measured under touch: at 915 × 412 and 844 × 390 the menu stands above
  its kebab from 8 px and scrolls to "Löschen"; at 1024 × 768 it opens
  below and scrolls, or above, whole, for a kebab low on the screen.
- **A range button is 44 × 44 under a coarse pointer** (40 × 32 before),
  and gives up its inline padding, so the 44 px minimum is every button's
  width, "YTD" and "Max" included: the group is 8 × 44 + 2 = 354 px. It is
  one row from a **376 px** viewport up (the toolbar is the viewport less
  22 px); at 360, 340 and 320 px (toolbars of 338, 318 and 298 px) eight
  44 px buttons do not fit, so the group wraps there, seven and one, and
  the floor stays. The chart toggles in the same toolbar take 44 px too
  (found while drawing): 32 → 44 px at 390 px; at 768 and 1200 px their
  two-line labels already made them 43.6 px. Their words sit in the middle
  of the box (`align-items: center`; measured 0.4 px off centre).
- **Why real sizes, not H6's padding and negative margin** (Amendment
  2026-10-03 — Touch targets and focus): the menu items stack, so boxes
  grown into their neighbours would overlap and make every boundary
  ambiguous; `.range-buttons` clips with `overflow: hidden`, so a hit area
  grown past the group would be clipped from hit testing too.

### The focus ring of the button family, the icon button and the chart toolbar *(issue 1062, rule ③; found while drawing)*

`:is(.button, .button-primary, .button-ghost, .button-danger,
.button-secondary):focus-visible` draws `outline: 2px solid
{colors.accent}; outline-offset: 2px`, the ring every other control draws
(Colors → Focus indicator). Measured on the delete dialog's "Abbrechen":
Chromium's `auto 1px` ring in the system colour before, the 2 px accent at
2 px after. The ring sits outside the fill, so the primary's accent fill
and the ring never merge; hover stays the fill change. **Found while
drawing, the same ring:** `.icon-button:focus-visible` changed colours only,
so the browser's ring still drew; it now draws the accent ring too.
`.chart-toggle` draws it at the 2 px offset, and `.range-button` draws it
**inset** (`outline-offset: -2px`), because its group clips an outset ring;
the KPI strip's cells take the same -2 px. *Amended 2026-10-07 (the PR γ
closing act, design critic 6 and 7):* the bucket chip's **+**
(`.bucket-chip-add`) draws the ring at 2 px, as the "+N" chip beside it
does, and its **×** (`.bucket-chip__remove`) draws it inset at -2 px,
because the × fills the pill's end and an outset ring would run over the
pill's edge; both drew Chromium's `auto 1px` black ring before. The
history's heading (`#transaction-history-heading`), which takes the focus
when a closing dialog's own write took its row (issue 912's fallback),
draws the ring at 2 px with {rounded.sm} corners, as the securities page's
result slot does when it takes the focus the same way; it too drew the
browser's ring. *Amended 2026-10-07 (the closing
act of PR γ, the design critic's third finding; issue 1164):* the view
switcher's quiet controls — "Ansichten", the active view's ⓘ and Wealth's
"Als Standard festlegen" — drew Chromium's `auto 1px` ring beside the chips'
accent one; they are named in the button family's rule and draw the 2 px
accent at 2 px (see "The view switcher's quiet controls" below).

### A page's result is an inline result *(issue 1064, pick J7 = A)*

- **The slots.** The transaction history (`#transactions-result`), Buckets
  (`#buckets-result`), Classifications (`#classifications-result`, on a
  tree and on the "new classification" page) and Risk's rule section
  (`#policy-rules-result`) answer an action through `AppShell.inline_result`
  instead of `.alert-success` / `.alert-error`: a success reads as a note
  ("Hinweis", the asterisk), a refusal as a problem ("Problem", the
  octagon), each with its dismiss and the two live regions that exist
  before any action. Front matter: `inline-result.page-slot`.
- **Accounts & depots has one slot.** It rendered the two-class alert a few
  lines from its own inline result; the alert's answers (a changed role, a
  created account, their refusals) now land in `#accounts-result`, beside
  the merge's and the delete's.
- **Why.** Under coral in the dark theme `.alert-success` and `.alert-error`
  were pixel-identical (the danger and coral inks are one value on one
  tint) and neither carried a word: the delete's "Transaktion gelöscht: …"
  and the raced "Diese Transaktion existiert nicht mehr." read the same
  (UX-DR7). The words are the data note's own (Voice and Tone: one word
  per severity), not "Erledigt" / "Fehler", which would be a fourth and a
  fifth.
- **Kept.** A refusal that names policy rules keeps its links (issue 871):
  the problem's body is `PolicyRuleReferences.message`, and
  `.data-note__body a` underlines them in the note's colour. The history's
  closing dialogs bring the shown note into view
  (`data-focus-result="#transactions-result .data-note"`), below the sticky
  top bar as the alert was.
- **The alert's footprint** (`.inline-result--page`, a class the component
  now takes): the band's side gutter (`margin-inline: clamp(16px, 2.4vw,
  28px)`) where the slot is a direct child of `.workspace-page`, 12 px
  above a result, and **nothing at rest**, so every page looks as it did
  until an action answers. The component's regions always hold whitespace,
  so its `:not(:empty)` margin never lifted and an empty slot was 8 px
  tall; the page slot asks `:has(> *)` instead. In a section's grid (Risk)
  the empty slot leaves the flow (`position: absolute`, still a live region
  in the accessibility tree), so the grid adds no gap for it; measured at
  rest, the gap above the next block is unchanged on all five pages
  (Risk's 28 px would have become 52). ~~The other inline results (Accounts'
  own, Snapshots, Securities) keep their footprint.~~ *Amended 2026-10-31
  (issue 1160, Sprint 21 board `mockups/ux-design-2026-10-09/08-shared-copy`):*
  every inline result takes no room at rest. The component's own region rule
  asks for a result (`.inline-result__region:has(> *)`, 8 px above and below
  it, as before), and in a section's grid every empty inline result leaves
  the flow, not only a page slot. Measured between the block above the slot
  and the block below: Accounts 52 → 28 px at 980 and 390 px (the 8 px slot
  and one 16 px grid gap), Securities 8 → 0 px, Snapshots 24 → 16 px; the
  Quotes tab's release result loses its 8 px.
- **Not changed.** In-dialog refusals and the Imports page keep their
  alerts (they are not page result slots), and "Classification not found"
  is a page's state, not an action's answer.
- **Not built (J7 B):** a glyph inside the old alert with the word only
  visually hidden. In the dark the outcome would have ridden on a 14 px
  shape alone, and it kept a component the inventory retires.

### Flush tables and the tooltip's alignment *(issues 1069 and 1071, rules ⑤ and ⑥)*

- **`.drift-table, .cash-table` carry no top margin.** All five call sites
  (the allocation tree, the flat positions, the Holdings cash table and
  the two snapshot tables) sit in a bordered `.data-table-wrapper`, so the
  1rem was a 17 px band inside the border. The head row now sits on the
  wrapper's top border (measured 17 → 1 px, the border, at every width).
- **A tooltip is a paragraph wherever it sits:** `.metric-tooltip p` sets
  `text-align: start` on the class, H4 (c′)'s reasoning carried one
  property further. In a `th.num`, the Drift ⓘ, it inherited the right
  alignment and read ragged on the left (measured `right` → `start`).

### Accounts & depots *(issue 1085, pick J7.2 = A, rules ⑦, ⑧ and ⑨)*

- **The balance's date says what it is:** "letzte Buchung 31.03.2026"
  (English "last booking …"), the KPI strip's own word for the same kind
  of date, under a msgid of its own; "as of %{date}" ("Stand …") stays at
  its three real as-of call sites. The date is the newest booking that
  moved the balance (`Ledger.cash_activity_dates/1`); a set balance is a
  booking too. "Stand 31.03.2026" read as a six-month-old balance when it
  was today's. **Not built (J7.2 B):** "unverändert seit …", which invites
  the same worry in a new word. **One line from 1200 px**, as the board
  draws it (`white-space: nowrap`; the review of U5): the longer words
  wrapped at 1200 px and made every cash row 15 px taller. German on the
  demo seed fits unwrapped from 1140 px without the table scrolling, and
  1200 leaves room for longer names. Narrower, the accounts table's own
  width decides (issue 1145) and the line wraps, as "Stand …" did at 768
  and 1024 px.
- **The card wherever the table does not fit** *(Sprint 21 pick N15 = A,
  board `mockups/ux-design-2026-10-09/05-accounts` ①, issue 1145)*: the
  table's wrapper is a query container (`container: accounts /
  inline-size`), and the card — the hidden head, the stacked band, every
  kebab at the end of its own name line, the role label and both row ⓘ,
  the static picker — is chosen by `@container accounts (width < 840px)`
  instead of `@media (max-width: 640px)`. Between the phone rule and the
  width the table needs, it grew past its non-scrolling wrapper and
  `.workspace-page`'s clip cut its kebab column, then its bucket cell (at
  768 px, and at 1024 px with the sidebar open). A container query, not a
  viewport breakpoint, because the sidebar moves the table's width by 220,
  72 or 0 px at one viewport. **The bound:** 618 px of columns that do not
  depend on the data (Währung 80, Liquiditätsrolle with its ⓘ 155, Saldo
  121, Buckets 220, the kebab 42) and the Name column's floor of 13.5 rem
  (216 px, which holds a 27-letter compound on a cash row's indented line)
  make 834 px; a seven-digit balance widens Saldo by 4 px, so 840. A name
  longer than the floor breaks inside its cell (`overflow-wrap: anywhere`),
  so no stored name moves the bound. The amount and "Saldo setzen" never
  wrap (`white-space: nowrap`; the amount dropped "EUR" to a second line).
  The wrapper stays `overflow: visible`, so the bucket picker still
  escapes it; in the table the picker opens leftward from its chip group's
  end (`left: auto; right: 0`, as the Buckets head's
  `.metric-tooltip--end` panel), because the floor moved the bucket cell
  right and a picker anchored at its start ran up to 33 px past the page's
  right edge just above the bound (the review of γ5). The card's picker
  stays static and full-width. **Not built:** N15 B (the wrapper scrolls; the picker and the
  head's two ⓘ panels would move to the top layer) and C (the table gives
  up 80 px and stays cut). Front matter: `bucket-cell.card`.
- **The role label's breakpoint** (⑦): the select's label renders as
  `.liquidity-role-field__label` (11 px, 600, {colors.text-muted}) and is
  visually hidden only where the table shows its head
  (`@container accounts (width >= 840px)`, the exact complement of the
  card's `width < 840px`; it was `@media (width > 640px)` against
  `max-width: 640px` until Sprint 21's N15 = A; `min-width: 641px` once
  left fractional widths between them with neither), where the column head
  states it. In the card the head is hidden too, so the card now
  reads "Liquiditätsrolle ⓘ
  [Verfügbares Cash]": the role's ⓘ (issue 1090) stands beside its word
  instead of opening the row alone (measured at 390 px: the label 94 × 15,
  the ⓘ moved from x 30 to x 130). Under a coarse pointer the field keeps
  {spacing.3} between the label, the ⓘ and the select: the ⓘ's touch ring
  reaches 8 px past its circle, and with the 6 px gap it covered the
  select's left edge, where a tap opened the definition (measured after:
  the ring ends 4 px before the select). Front matter: `bucket-cell.role`.
  **The card names the bucket cell the same way** *(Sprint 21 pick N16 =
  A, board `mockups/ux-design-2026-10-09/05-accounts` ②, issue 1162)*:
  "Buckets ⓘ" opens each chip group (`.bucket-chip-group__label`, a
  `<div>` because it holds the ⓘ's `<details>`; 11 px, 600,
  {colors.text-muted}, the role label's voice), shown only where the head
  is hidden and `display: none` beside it, where the head says it once. The
  label is the head's own msgid; the ⓘ is the row copy that trailed the
  scope line since board 08 and explained a word the card never showed.
  The scope line keeps its sentence only. Measured at 390 px on a
  27-letter cash account: the word at x 26–69 on the chips' line, its ⓘ
  10 px after it; the cell 296 × 78 px. **Not built:** N16 B ("Buckets ·"
  before the scope sentence, the ⓘ still 181 px after the word) and C (no
  ⓘ on the card).
- **The chips' 44 px** (⑧): under a coarse pointer the chip's × and + are
  44 × 44 (they were 24 × 24 and 32 × 34, the two sub-floor values UX-DR6's
  amendment 2 rejects), and a chip holding a × gives up its block and right
  padding, so the × fills its end and the chip is 46 px tall; the ×'s
  corners are the pill's end (`border-radius: 0 999px 999px 0`), and it
  carries no shadow at any width (the base button's shadow and 8 px corners
  drew a box inside the pill, most visibly in the dark). Not H6's
  negative margin: the chips wrap onto lines 5 px apart. **Found while
  drawing, fixed with it:** the + is the 22 × 22 it declares on the desktop
  (`min-height: 0`; the base button's floor made it 22 × 34, the H6.2
  class), and under a coarse pointer the card's role select (24 px) and
  "Saldo setzen" (34 px) take 44 px. Front matter: `bucket-cell.target-size`.
  **The × on the desktop** *(Sprint 21, board
  `mockups/ux-design-2026-10-09/05-accounts` ③, issue 1161, before/after)*:
  outside a coarse pointer the × is the 22 × 22 the + declares (`width`,
  `height`, `min-height: 0`, `padding: 0`), its corners the pill's end at
  every width, and a chip holding one gives up its block and right padding
  there too. The base button's 34 px floor made it 12.5 × 34 and every chip
  holding one 40 px tall; the 22 × 22 alone left it 28 px (found while
  drawing). Measured at 1200 px: the chip 88.5 × 40 → 90.1 × 24 px (a chip
  without a ×: 23.9 px). The coarse 44 × 44 still wins on touch, and the
  inset focus ring fits the shape.
- **The muted arrow** (⑨): `.merge-record__arrow` takes {colors.text-muted},
  the source's own colour ("muted source, muted arrow, accent target"),
  because it carries the direction (the hidden "in" serves a screen reader
  only) and {colors.text-subtle} is barred from content (2.64:1 light,
  3.03:1 dark before; 5.89:1 and 5.91:1 after). The merge preview's
  `.merge-route__arrow` already takes text-muted. Amended in place under
  Accounts & depots: the merge records.

### The merge record's ISIN line *(issue 1067)*

The line keys on the ISINs the record holds, not on the choice it was
given: with an ISIN on **both** sides it reads the choice the merge required
("<ISIN> bleibt; <ISIN> ist jetzt frühere ISIN", or "… übernommen; …"); on
the **source only** "<ISIN> von der Quelle übernommen"; on the **target
only** or on **neither**, nothing changed and there is no line: the record
lists only lines with something to say. An API or MCP merge records a
choice as given even when none was required, so two ISIN-less securities
printed "bleibt; ist jetzt frühere ISIN" with both slots empty, and a
one-sided pair one slot empty. The payload is unchanged; the agent reads
the choice verbatim. *Amended 2026-10-08 (issue 1159):* a merge now records
the choice, and the ISIN change's date, only where it made that choice, both
sides carrying an ISIN; a record written before keeps the choice as given,
and the line still keys on the stored ISINs, so it reads the same.

### The coarse ⓘ *(board `mockups/ux-design-2026-10-04/04-trades`, found while drawing 3)*

Under a coarse pointer every ⓘ summary, the 28 px circle and the labelled
pill alike, carries a transparent ring: `::before` with `inset: -9px`,
placed from the 26 px padding box inside its 1 px border, so its target is
44 × 44 while its picture is unchanged (28 × 28 before and after; the target
measured 28 → 44 on the stat cards, the Drift head, the Views ⓘ and both
phone ⓘ of Accounts). The ring is drawn in no colour. A table clips its
cells (`table { overflow: hidden }`), so a drift head holding an ⓘ takes
9 px of block padding under a coarse pointer and the ring fits inside the
table (it measured 44 × 43 without). UX-DR6 asks for an effective target,
and this is the first one built without a visible box: the circle at 44 px
would have doubled every stat card's corner and grown every line the ⓘ
stands in. EXPERIENCE.md's UX-DR6 inventory gains the class, which its
2026-08-05 count read as covered. *Amended 2026-10-07 (the closing act of
PR γ, the design critic's third finding; issue 1164):* "every ⓘ summary"
had missed the view switcher's, a bare glyph outside `.metric-tooltip`
(14 × 20 px under touch, 13 × 18 at 1024 px). It is named in the ring's
rule and takes the 26 px box the ring is placed from, so it measures
44 × 44 as well (next part).

### The view switcher's quiet controls *(added 2026-10-07; issue 1164; the closing act of PR γ, the design critic's third finding)*

U7 put `PortfolixirWeb.ViewSwitcher` on the classification screen, where its
chips met the floor (`.view-chip`, 44 px under a coarse pointer since issue
446's block) and its quiet controls did not. The component's anatomy and
markup are unchanged; this is CSS conformance under board 07's rules.

- **"Ansichten"** (`.view-switcher__manage`) is a real 44 px box under a
  coarse pointer: `display: inline-flex`, `min-height: 44px`, its icon and
  word 4 px apart as before (`gap: var(--space-1)`, measured 4.3 → 4.0 px).
  Measured 85 × 19 → 84 × 44 on the classification screen and on Wealth, at
  390 and 1024 px. With a mouse it is unchanged.
- **Wealth's "Als Standard festlegen"** (`.view-switcher .button-mini`)
  takes `min-height: 44px` under a coarse pointer: 34 → 44 px.
- **The active view's ⓘ** (`.view-switcher__help summary`) keeps its glyph in
  a 26 × 26 box (`inline-flex`, centred, `position: relative`) and carries
  the coarse ⓘ ring, so its target is 44 × 44 (14 × 20 before); a tap 21 px
  from its centre on each side lands on it. The ring reaches 9 px past the
  box, so under a coarse pointer the switcher's items stand 12 px apart
  (`column-gap: var(--space-3)`, 8 px before): at 8 px the ring reached 1 px
  into "Ansichten", at 12 it ends 3 px before it, as the role field's
  12 px keeps its ⓘ's ring off the select.
- **Real sizes in a row of 44 px chips**, not H6's padding: the row is 44 px
  tall already, so on the desktop's one line nothing moves; on a phone the
  line that holds "Ansichten" grows to 44 px (the switcher 72 → 96 px tall
  under "Alles" at 390 px, 99 → 130 with a view active).
- **The focus ring:** all three draw the 2 px accent at a 2 px offset, from
  the button family's rule (above), where Chromium drew `auto 1px`.

### A missing logo file counts as a missing logo *(issue 933, PR β B2)*

Recorded here because Part 7 of the design pass lists it: a security whose
logo file is gone (`logo_file_missing`) renders the monogram or the flag,
counts in the Overview's existing "ohne Logo" finding, and is listed by
`?dq=missing_logo`, the same set; the logo dialog's sentence for it is the
2026-10-06 amendment above.

## Amendment 2026-10-08 — Import preview: bookings already imported with a different amount *(Sprint 19 pick J9 = A, board `mockups/ux-design-2026-10-04/09-import-correction`; Sprint 20 board `mockups/ux-design-2026-10-07/01-import-preview` ⑧; ADR-0053 §6 and A6, Sprint 20 PR α A2)*

A re-dropped Portfolio Performance export whose rows hit stored content
hashes, and whose stored cash differs from what the rows book today, shows
the bookings it corrects in a section of its own with its own confirm. Built
in `PortfolixirWeb.ImportsLive` on `Imports.cash_corrections/2` and
`Imports.correct_cash/3`.

- **Its place.** A `.panel.inner` (`#import-correction`) of its own,
  **outside** the apply form `#pp-import-apply`, after the counts by kind and
  the parser warnings and before the mapping: it needs no mapping, and its
  button is a different act from "Confirm import", which still inserts and
  changes nothing on a hash hit (ADR-0050 §3, K8).
- **Its wording.** Heading "Already imported, with a different amount" /
  "Bereits importiert, mit anderem Betrag": the page's own "already
  imported" plus what differs, never "wrong" (the operator did nothing
  wrong) and never "hash". The finding is ONE `attention` data note
  (UX-DR17, `data-role="import-correction"`) whose body holds, in order, the
  sentence, the list, the total and the remedy (rule 3: the remedy is a
  child of the note). **The sentence names the Portfolio Performance file,
  not a column of one format (board 01 ⑧)**, plural-aware, **and is true
  for both readings the correction meets** *(amended 2026-10-08, board
  `mockups/ux-design-2026-10-07/03-correction-sentence` ①, the α closing
  act's CH3 = EC-F4)*: "%{count} bookings already imported differ from
  this file: they were booked as an earlier version of the import read
  their rows — a CSV row's gross value, or a cash amount that also held
  the tax refund booked beside it. The Portfolio Performance file states
  what the account moved; the difference is the row's fees and taxes, or
  that refund." / "5 bereits importierte Buchungen weichen von dieser
  Datei ab: Gebucht ist, wie eine frühere Version des Imports ihre Zeilen
  las — der Bruttowert einer CSV-Zeile oder ein Geldbetrag, der auch die
  daneben gebuchte Steuererstattung enthielt. Was das Konto bewegt, nennt
  die Portfolio-Performance-Datei; die Differenz sind die Gebühren und
  Steuern der Zeile oder diese Erstattung." (singular "One booking …: it
  was booked as an earlier version of the import read its row …" / "Eine
  bereits importierte Buchung weicht … ihre Zeile las …"). The sentence
  of board 01 ⑧, "what was booked is the gross value … The difference is
  the row's fees and taxes.", is retired: since A6 the section also lists
  a JSON or converter row whose refund was counted twice (A1), where
  nothing booked is a gross value and the difference is that refund.
  Board 09's "(Spalte „Betrag“) … als „Gesamtpreis“" is retired too: a JSON
  v1 file has neither column.
- **Its columns.** Row · Date · Booking · Booked · Corrected · Difference
  (Zeile · Datum · Buchung · Gebucht · Korrigiert · Differenz) in a
  `.data-table` (`#import-correction-table`) *(amended 2026-10-09, board
  `mockups/ux-design-2026-10-07/03-correction-sentence` ④, the α closing
  act's second fix round, UAT-4: board 09's middle column "Per the file" /
  "Laut Datei" shows what the correction writes — for a refund counted
  twice (A1) the file's cash less that refund, +95,00 where the file states
  120,00 — so it is named "Corrected" / "Korrigiert"; decided by the fix
  round's orchestrator, it flips by the owner's comment)*; a split-off tax
  refund (listed when its cash was changed by hand) is named by its row and
  kind, "4 (Tax refund)" / "4 (Steuererstattung)", here, in its phone row and in the
  dialog's subject, as the done page names it *(amended 2026-10-08, the α
  closing act's EC-F7)*; the booking is "kind · security
  · account" in one cell, each stored name in `<bdi>`, as the history's phone
  row reads; the three figures are signed cash effects on the booking's own
  account (a debit negative), each in its sign colour (`is-positive` /
  `is-negative` from the displayed sign; "semantic colour wherever a sign
  exists").
- **What changes with the cash** stands under the booking in the basis voice
  (`.import-correction__legs`, 12 px muted, one line per `<span>`):
  - a cross-currency trade's settlement, "Settlement booked: 125.00 EUR =
    156.25 USD" / "Settlement per the file: 100.00 EUR = 125.00 USD"
    (ADR-0015: the legs change in the same write, so the settlement guard
    holds);
  - a JSON purchase's or sale's price, "Price booked: 12.50 EUR" / "Price
    per the file: 10.00 EUR" (A2, A6). **Added to board 09**, which drew a
    CSV file, where no price changes: a write the dialog performs is said
    before it.
- **Phone rows under 560 px** (UX-DR27): the table hides and
  `#import-correction-phone-rows` shows two-line rows — the security, or the
  account for a row without one, over "Row N · date · kind · account"; the
  difference over "booked → corrected" (no column word, so board 03 ④
  changes nothing here); the legs and the price under the subject. Under 560 px the note's body takes the note's full width, under
  the glyph and the word.
- **The total per account** (`.import-correction__total`, the body's colour,
  tabular figures): "Together **-25.51 EUR**: Girokonto -24.31 EUR,
  Tagesgeld -1.20 EUR." / "Zusammen … ", the total bold in its sign colour.
  Accounts of different currencies have no common total: the line then
  reads "Per account: …" / "Je Konto: …".
- **The remedy** (`.import-correction__foot`): "Correct N bookings…" /
  "N Buchungen korrigieren…" (`.button`, an ellipsis because a dialog
  follows; singular "Correct one booking…" / "Eine Buchung korrigieren…"),
  beside the basis line "a step of its own, apart from “Confirm import”" /
  "ein eigener Schritt, unabhängig von „Import bestätigen“".
- **The confirm dialog** (`#import-correction-dialog`, `.modal
  .import-correction-dialog` on the `ModalDialog` hook) **joins the narrow
  destructive modal's selector lists** beside `.quote-release-dialog` and
  `.booking-delete-dialog` (460 px; the bottom sheet under 720 px, the
  confirm on its own first line, Cancel on the next) and reuses
  `.booking-delete__subject`: title "Correct booked amounts" / "Gebuchte
  Beträge korrigieren"; the subject box "5 bookings · Rows 2, 5, 8, 11, 13 ·
  Girokonto, Tagesgeld" over the total and "Difference" / "Differenz", the
  table's column word *(amended 2026-10-08, board
  `mockups/ux-design-2026-10-07/03-correction-sentence` ②; board 09's
  "Fees and taxes" is false for a refund counted twice)*, both only when
  the accounts share a currency: without a common total the box shows
  neither figure nor caption *(board 03 ③)*; the consequence,
  "Afterwards Girokonto has 24.31 EUR less and Tagesgeld has 1.20 EUR less."
  / "Danach hat Girokonto 24,31 EUR weniger und Tagesgeld 1,20 EUR
  weniger.", one sentence per trade whose settlement or price changes ("Beim
  Kauf von … am … ändert sich die Abrechnung mit: 1.500,00 EUR = 1.633,50
  USD." / "… ändert sich der Kurs mit: …"), and "Balances, valuation, return
  and income are recalculated."; then the journal sentence, "Each change is
  kept in the journal with the previous amount; the import hashes stay as
  they are, so importing the same file again books nothing." / "Jede
  Änderung wird mit dem bisherigen Betrag im Journal festgehalten; die
  Import-Hashes bleiben, wie sie sind, also bucht ein erneuter Import
  derselben Datei nichts." Cancel is focused first.
- **Its confirm is primary, not danger** ("Correct 5 bookings" / "5
  Buchungen korrigieren", `.button-primary`): nothing is lost — every
  replaced value stays in the journal with its before-image and is readable
  in the file. Danger marks a loss the screen cannot take back (delete,
  merge, release).
- **The result line stands where the section stood**: the page's inline
  result slot (`#import-correction-result`, `.inline-result--page`, no
  footprint at rest) shows "Correcting…" while the write runs and then the
  note "5 bookings corrected: Girokonto -24.31 EUR, Tagesgeld -1.20 EUR. The
  journal keeps the previous amounts." / "5 Buchungen korrigiert: … Das
  Journal hält die bisherigen Beträge.", until it is dismissed or the next
  action. *(Amended 2026-10-31, #1194; ADR-0053 K22:)* a confirm that moves
  no cash account (a JSON trade corrected on its price alone) reads "One
  booking corrected: the price, the cash kept. The journal keeps the
  previous price." / „Eine Buchung korrigiert: der Kurs, der Betrag bleibt.
  Das Journal hält den bisherigen Kurs.“ The section is read again after the write, so a corrected file
  shows none; the dialog returns the focus to the result slot. A refused
  write is a `problem` result naming the row and the reason, and nothing is
  corrected.
- **Nothing differs: no section and no all-clear** (UX-DR2) — no "the
  amounts agree" badge. A file whose rows are all hash hits says only what
  the 2026-09-26 amendment's nothing-to-import note says.
- **The import confirmed first** leaves the listed bookings as they were
  (K8); the done page says so in `.import-skipped`'s form
  (`data-role="correction-not-applied"`): "5 bookings already imported with
  a different amount from the file are not corrected. Drop the same file
  again to correct them." / "5 bereits importierte Buchungen mit anderem
  Betrag als in der Datei sind nicht korrigiert. Dieselbe Datei erneut
  ablegen, um sie zu korrigieren."
  *(Amended 2026-10-31, #1205; ADR-0053 A12:)* a row the economic layer
  skipped whose stored booking the correction lists (found by its date and
  figures) is not named under „eine bestehende Buchung hat … denselben
  Betrag“: it stands in a skip group of its own, open
  (`data-layer="differs"`), „bereits importiert, mit anderem Betrag — von
  diesem Import nicht korrigiert“ ("already imported, with a different
  amount — not corrected by this import"), each line ending „— 18,50 EUR
  gespeichert“ ("— 18.50 EUR stored"), the stored booking's amount.
- **Superseded on board 09:** its "a file with no Gesamtpreis (a converter
  file) never shows it" — since A6 a converter file whose negative Steuern
  was counted twice shows the section too. The new row-error reasons of
  Part 9's list are recorded in the 2026-10-06 amendment above.
- *Amended 2026-10-31 (Sprint 21 α7, pick N21 = A, board
  `mockups/ux-design-2026-10-09/07-imports`; ADR-0053 A10–A12; issues 1193,
  1194, 1205, 1197):*
  - **Four line states, one table, file order.** A hash hit or a row found
    by its figures that one booking alone matches keeps its confirm; a row
    found by its figures says so in a muted state line under its booking
    (`.import-correction__state`): „Über Datum und Beträge gefunden:
    Portfolio Performance schreibt diesen Eintrag seit dem Import anders.“
    (a CSV: „diese Zeile“). A line the confirm leaves reads **bleibt** in its
    „Korrigiert“ cell (`td.import-correction__kept`, muted; `tr[data-state=
    "kept"]`) and states its reason under its booking in the text colour,
    the reason bold (`.import-correction__state--kept`): **Nicht automatisch
    korrigierbar** (a stored booking whose row the preview refuses, its
    figures per cash account and the remedy by hand, „Historie“ a link to
    `/transactions`), **Seit dem Import von Hand geändert** (date) — bleibt,
    wie es ist. Laut Datei: +7,80. (or „Der Betrag stimmt mit der Datei
    überein, der Kurs nicht.“), **2 gespeicherte Buchungen passen** zu Datum
    und Beträgen — bleibt, wie es ist. Die richtige von Hand in der Historie
    korrigieren., and **Eintrag N beansprucht dieselbe Buchung** — bleibt,
    wie es ist. A refused booking edited by hand reads as edited. On a phone
    row the state is the row's last child and spans it.
  - **Each cash account on a line of its own** *(amended 2026-10-31, #1193;
    ADR-0053 A10, K20)*: a booking that moves a second cash account (a
    transfer's receiver) shows it on a line under its booking, in the table
    (`tr[data-role="import-correction-account"]`, the account's name in the
    „Buchung“ cell, Zeile and Datum empty) and as a phone row of its own:
    gebucht, korrigiert (or **bleibt**), Differenz. K20's transfer reads
    Test-Cash -100,00 bleibt 0,00, then Test-Savings +105,00 bleibt -5,00.
  - *Amended 2026-10-31 (Sprint 21 follow-up; ADR-0053 A9, A10, and its
    note of 2026-10-31 under A12):* a refused line gives the remedy of the
    rule that refused its row — A5's sale and booking, A8's transfer and
    delivery, and A9's fee refund beside a tax refund: **Nicht automatisch
    korrigierbar** — bleibt, wie es ist: Eine Gebührenerstattung bucht der
    Import noch nicht, die Gebühren des Verkaufs bleiben also wie
    gespeichert bei 7,00. In der Historie von Hand richtigstellen: den
    Verkauf auf 95,00 ändern; die Steuererstattung ist schon gebucht. („der
    Buchung“ / „die Buchung“ for any other kind.) A refused booking on whose
    every account the stored figure agrees with the file is not listed (an
    A9 row without a negative tax). A booking entered by hand (a create by
    any actor other than the importer) that a row's figures match reads
    **Seit dem Import von Hand geändert** with the date of its entry, not
    confirmable.
  - **"Von Hand"** means any journal actor other than the importer and the
    correction itself — an API token included (board 07, found while
    drawing 11); a backfill's settlement legs, a merge's re-pointing and a
    note are not a hand edit.
  - **The split sentence.** All lines confirmable: the sentence as before.
    Mixed: „7 bereits importierte Buchungen weichen von dieser Datei ab. 3
    davon korrigiert der Schritt unten: [the cause sentence] 4 bleiben, wie
    sie sind; jede Zeile nennt den Grund.“ — the cause covers only the
    lines the confirm corrects. Only kept lines: „Eine bereits importierte
    Buchung weicht von dieser Datei ab und bleibt, wie sie ist; die Zeile
    nennt den Grund.“, with **no total and no button**.
  - **The confirm counts what it writes.** The total („Die 3 Buchungen, die
    der Schritt korrigiert, zusammen -23,61 EUR: …“ when lines stay), the
    button („3 Buchungen korrigieren…“), the dialog's subject and the done
    page's not-applied note count only the confirmable lines; the dialog
    adds „Die 4 übrigen Einträge der Liste bleiben, wie sie sind.“
    (`data-role="import-correction-kept"`).
  - **The confirm writes what its dialog offered** *(amended 2026-10-31,
    #1205; ADR-0053's note of 2026-10-31 under A12, decided while building;
    flips by the owner's comment)*: the page sends the lines its
    dialog offered, and the confirm writes only those that still carry a
    confirm under its lock. A line it finds there that the dialog did not
    offer (a row found by its date and figures after the dry run stopped, a
    twin whose other twin was deleted meanwhile) is not written; the result
    line adds, after the corrected bookings, „Eine weitere Buchung mit
    anderem Betrag als in der Datei wurde seit der Anzeige der Liste
    gefunden und ist nicht korrigiert. Dieselbe Datei erneut ablegen, um sie
    zu korrigieren.“ (EN "One more booking with a different amount from the
    file was found since the list was shown and is not corrected. Drop the
    same file again to correct it."), the done page's remedy; with none
    corrected it opens „Keine Buchung wurde korrigiert.“ ("No booking was
    corrected.").
  - **A set balance that absorbs the change (#1197).** Per account, when
    its latest set balance is dated on or after a corrected booking, the
    dialog names it: „Bei Tagesgeld nimmt der gesetzte Saldo vom 01.10.2026
    die 1,20 EUR auf: Sein Kontostand bleibt, wie er ist.“; where it absorbs
    only part (a set balance between two corrected bookings): „… nimmt der
    gesetzte Saldo vom 01.07.2026 25,00 EUR der 50,00 EUR auf: Sein
    Kontostand ändert sich um -25,00 EUR.“ „Danach …“ names only what still
    moves. The result adds „— den Kontostand von Tagesgeld hält der gesetzte
    Saldo vom 01.10.2026“.
  - **The table's floor.** `.data-table-wrapper > #import-correction-table
    { min-width: min-content }`: the table fills the note and its text cells
    wrap; it scrolls only when even its min-content does not fit (board 07,
    found while drawing 1). The price stays in the detail lines; no „Kurs“
    column.
  - **The parser warning of a stored refused row** *(amended 2026-10-31,
    the board's pointer built)*: when the section lists its stored booking
    (a live booking holds the row's hash and a cash account's figure
    differs), the warning keeps the refusal's figures and ends „— bereits
    importiert; aufgeführt unter „Bereits importiert, mit anderem Betrag“.“
    (EN "— already imported; listed under “Already imported, with a
    different amount”."). A hash a merge retired, or an A9 row no account
    differs on, keeps its 2026-10-08 sentence ("already imported … cannot
    be corrected here"): there is no line to point to.
  - **While the dry run has not answered** *(built 2026-10-31; ADR-0053's
    consequences ask for the state, and board 07 draws no frame or string
    for it, so it is decided here and flips by comment)*: a row found by
    its date and figures needs the page's background dry run. Until it
    answers, the section lists what the import hash found and offers no
    confirm, no total and no dialog; its body carries `aria-busy="true"`
    and DESIGN.md's recomputing cue (the `.spinner`, the basis, the word)
    above the sentence: „über den Import-Hash gefunden · Abgleich über
    Datum und Beträge läuft“ (EN "found by import hash · comparing by date
    and figures"). With nothing found by hash yet, the section is a `note`
    holding the cue alone, „Abgleich über Datum und Beträge läuft“, and it
    goes when the answer finds nothing. The cue shows at once, as #1195's
    withheld row's does. A file no row of which can be matched by its
    figures (every row a hash hit, or no old reading differs) never shows
    the state.
  - **Deviations from board 07, with their reasons** *(recorded 2026-10-31)*:
    - **A price-only line keeps its confirm** (against found while drawing
      5, which made it always a kept line). ADR-0053 K22 wins: a JSON
      trade whose stored price differs from the file's is listed with a
      confirm unless its journal names a hand edit, whether its cash
      differs or agrees, and the confirm then writes the price alone. The
      board assumed only a hand edit separates a JSON trade's cash from its
      price (A2 derives one from the other); a booking stored with the
      file's cash but the old price and no other actor's edit is the case
      K22 pins, and the identities are the acceptance tests.
    - **The absorbing set balance is the latest, not the first** (against
      ⑧'s "the first set balance on or after its earliest corrected
      booking"). `Correction.absorbing_balances/1` names, per account, its
      latest set balance dated on or after a corrected booking: the balance
      the account shows is read from its latest anchor (ADR-0009), so the
      latest one is what keeps it where it is; an earlier set balance no
      longer holds it, and naming that one would name a figure the account
      no longer reads from.

## Amendment 2026-10-08 — A return on no cost basis, and the percent cells it changes *(Sprint 20 board `mockups/ux-design-2026-10-07/02-money-findings`, before/after; issue 1142, PR β B3; the board's found-while-drawing 4, 9, 10 and 11)*

Two percent cells the board found in the old form are repaired in the cells
issue 1142 changes (plan D-14):

- **Wealth → Holdings → Positions, "P&L %" / "G&V %"** (found while drawing
  4). The optional column printed the projection's raw fraction, every
  digit of it ("0,1871401151631477927063339731" under a "%" header). It now
  prints the house percent: `Format.signed_percent`, one decimal, the sign
  and "%" glued on ("+18,7%", "-5,1%", "0,0%" unsigned), in its sign colour
  decided on the percent as shown (`is-positive` / `is-negative` /
  `is-flat`, issue 1010's rule that every signed cell of a data table
  carries its colour). *Amended 2026-10-31 (issue 1125, Sprint 21 pick
  N5 = A, board `mockups/ux-design-2026-10-09/04-wealth-income` ①, citing
  ADR-0016 §4):* the table's money columns print as money (`Format.money`,
  two places); its price columns ("Ø Kosten", "Letzter Kurs") as the
  history prints a stored price (R10c, `stored_figure/1`); quantities keep
  their digits; a space precedes every suffix ("2.569,68 EUR", where it
  read "2.569,676EUR"). "G&V" joins the signed cells: `Format.signed_decimal`
  with two places, in its sign colour decided on the figure as displayed
  (found while drawing 1). The API and MCP keep serving every digit.
- **The security's Holdings tab, "%"** (found while drawing 11). It kept the
  form #1060 retired on the Trades tab: two decimals and a breaking space
  ("+18,71 %"), so "0,00 %" wrapped onto two lines in its 60 px cell at
  980 px, and its colour was taken from the amount beside it
  (`pnl_class(h.unrealized_pnl_abs)`), so a percent that reads "0,0" printed
  in the gain colour of a gain of 4,00. It is now the Trades tab's "%"
  (`signed_pa/1`: "+18,7%"), coloured by the percent as shown
  (`shown_percent_class/1`), as the Trades tab's "%" columns are since the
  Sprint 19 U2 review. The other figures of the tab are unchanged.
- **The security's Overview tab and the securities list** (issue 1201,
  Sprint 21, board `ux-design-2026-10-09/02-securities` ⑦ and its
  found-while-drawing 4). The Overview's Tagesänderung and 1J printed
  `signed_percent_or_dash/1`'s "+10,00 %", coloured from the raw value, so a
  day change of +0,0041 % read "0,00 %" in the gain colour. Both now print
  `signed_pa/1` ("0,0%", "+10,0%"), coloured by the percent as shown
  (`shown_percent_class/1`, `is-flat` at "0,0%"). Unrealisiert keeps its
  amount at two places, coloured by the amount as shown (`shown_class/2`);
  its sub-line's percent ("+26,1%") is a `decimal-positive` /
  `decimal-negative` span inside the muted line, the phone rows'
  second-line anatomy. The securities list's Tagesänderung %, Performance
  1M and Performance 1J columns and the phone row's day change take the
  same form and the same colour rule (`render_cell(:percent_signed)`,
  `phone_change/1`), with `is-flat` at "0,0%". No signed percent on the
  security pages keeps the retired form; the bond strip's yields keep two
  places and a space by their own entry.

**A return on no cost basis is the reason dash** (issue 1142, plan D-6).
A closed trade whose basis is zero (a buy booked at 0,00 with no fees or
taxes: bonus shares) and a position or open lot whose cost is zero (shares
delivered in at no cost: a spin-off) have no percentage return. "0,0%" read
as a flat trade; a share that cost nothing rose by an undefined percentage,
not by none. The precedent is the category result ("a category with no cost
has no result to state, and a zero would claim it is flat").

- **Where:** the Trades facet's Result cell (its sub-line under the amount)
  and phone row; the security's Trades tab, both "%" columns (open lots and
  closed trades) and its phone row; the security's Holdings tab "%"; and
  Wealth's "P&L %". Each is the existing muted dash with #1089's reason
  anatomy (Sprint 19's pick J4): `aria-hidden` "—", the reason in the
  `title` ("Keine Rendite: keine Kostenbasis" / "No return: no cost
  basis") and in a `.visually-hidden` sentence ("keine Rendite, keine
  Kostenbasis" / "no return, no cost basis"). The figure beside it keeps
  its amount: the facet's Result still reads "+330,00 EUR", the open lot
  "+167,20", the holding "+336,00", in their sign colours. The dash takes
  the dash's colour, never the amount's.
- **The p. a. cell's reason comes first:** a trade on no cost carries the
  p. a. dash with "Keine annualisierte Rendite: keine Kostenbasis" /
  "keine annualisierte Rendite, keine Kostenbasis", before the 365-day rule
  and the solver's reason. With no cost there is nothing to annualize,
  however long the trade was held (the API's `annualized_return_reason`
  `no_cost_basis`).
- **At 390 px the reason is on the row, in words:** the phone rows of the
  facet and of the Trades tab read "— keine Kostenbasis" / "— no cost basis"
  (`span[data-role="return-absent"]`, the dash `aria-hidden`) where
  "0,0% gesamt" (facet) or "0,0%" (tab) stood. No "gesamt": there is no
  total return to qualify. The row's hidden `pa-absent` sentence reads "keine
  Rendite, keine Kostenbasis". Measured on the board: the line is 118 px wide
  on one 15 px line, and the rows keep their heights (59/60 px). The basis
  line is not the place: a zero basis is a fact about one booking that the
  phone row does not show, and a touch screen has no `title`.
- **The Overview card "Abgeschlossene Trades"** (found while drawing 9): a
  trade on no cost reads "— keine Kostenbasis" under its result, as the
  phone rows do, where it read "0,0% gesamt".
- **Not the plain dash:** a position or lot with no price, or with no
  derivable native cost, keeps the plain "—" with no reason. Its percentage
  is missing for want of a price, not of a cost. The cell knows which by the
  amount beside it: a gain or loss with no percentage is one on no cost.
- **One general muted-dash rule** (board rule ②): `.data-table
  td.trade-pa--na { color: var(--color-text-muted) }` (0,2,1) outranks
  `.data-table tbody td { color }` (0,1,2) in every data table. It replaces
  the two scoped copies (`#realized-trades-table td.trade-pa--na`,
  `#detail-closed-trades-table td.trade-pa--na`), as issue 1010 did for the
  sign colours, because the open lots' table has no id and the Holdings
  tab's and Wealth's cells carry the dash too.

## Amendment 2026-10-08 — A category below level 32 is refused *(Sprint 20 PR γ, C3; issue 940; board `mockups/ux-design-2026-10-07/02-money-findings`, before / after)*

- **The refusal.** "Hinzufügen" with a parent on level 32 creates nothing
  and answers in the page's result slot (`#classifications-result`, the
  inline result of issue 1064) as a problem: "Nicht angelegt: Unter
  „Stufe 32“ läge die neue Kategorie auf Ebene 33 — eine Klassifizierung hat
  höchstens 32 Ebenen. Bei „Übergeordnet“ eine Kategorie weiter oben
  wählen." English: "Not added: under “…” the new category would sit on
  level 33 — a classification has at most 32 levels. Under “Parent”, pick a
  category higher up." The parent's stored name sits in `<bdi>` (H8.8);
  "Übergeordnet" / "Parent" is the select's own label. The sentence is its
  own message, not `changeset_error/1`'s field-prefixed one.
- **It comes to the operator** (found while drawing, 5): a refusal of
  "Hinzufügen" is brought into view and focused (`focus-into-view`), as a
  plan write's is, because the form sits 570 px below the slot at 980 px.
  The form keeps what was typed.
- **A move** *(issue 1211, Sprint 21 γ6; board
  `ux-design-2026-10-09/06-classifications` ②, pick N18 A; replaces "A move
  has no control on this screen")* is made in the category's edit form (✎):
  - **"Übergeordnet" / "Parent"** is a select in `.recolor-label`, the
    built-in tree's colour-label style, after the description: "— Oberste
    Ebene —" and every category of the tree, indented as in "Neue
    Kategorie", the current parent selected. The category itself and its
    descendants are left out, so the cycle the context refuses cannot be
    picked; a parent that would push the subtree past level 32 is listed and
    refused on save. The select is capped at `min(16rem, 100%)`, a rule
    scoped to the page so it outranks the page's "controls shrink to the
    column" rule (the γ closing act, DC1); the description's basis drops
    from 14 to 10 rem while the select is there, so the form keeps one line
    at 1200 px.
  - **The answer** sits in the page's result slot, as every write here does:
    "„USA“ liegt jetzt unter „Amerika“." / "“USA” now sits under
    “Amerika”.", or "„USA“ liegt jetzt auf der obersten Ebene." / "“USA” now
    sits on the top level.", the stored names in `<bdi>` (H8.8). An edit
    that does not change the parent keeps "Kategorie aktualisiert".
  - **The new parent chain renders open** (found while drawing, 6):
    categories render closed unless the tree is filtered, so the moved row
    would otherwise leave the screen. ✎ opens the edited category and its
    ancestors the same way, so the edit form is on the screen at once
    (issue 1323; the γ closing act, DC2).
  - **The refusal past level 32** is a problem in the slot, brought into
    view and focused as "Hinzufügen"'s is, the form left open: "Nicht
    verschoben: Unter „Stufe 31“ käme eine Kategorie auf Ebene 33 — eine
    Klassifizierung hat höchstens 32 Ebenen. Bei „Übergeordnet“ eine
    Kategorie weiter oben wählen." / "Not moved: under “Stufe 31” a category
    would sit on level 33 — a classification has at most 32 levels. Under
    “Parent”, pick a category higher up." The level is the changeset's own:
    the deepest level the moved subtree would reach. A cycle that a
    concurrent edit makes possible keeps the changeset's "Übergeordnete
    Kategorie würde die Kategorie zu ihrer eigenen Oberkategorie machen".
  The API and MCP move a category the same way (`parent_id` on the update).
- **The parent field's other refusals read German** (found while drawing,
  6; fixed on the branch under the plan's D-14, which the board document
  sanctions: "fix in the story, on the message path it touches"). The page's
  field-prefixed changeset message labelled `parent_id` through
  `Phoenix.Naming.humanize/1`, in English, so the cycle refusal read
  "Parent würde die Kategorie zu ihrer eigenen Oberkategorie machen". The
  field now has its own label: "Übergeordnete Kategorie würde die Kategorie
  zu ihrer eigenen Oberkategorie machen" (English: "Parent category would
  make the category its own ancestor"), and the same label opens "… muss
  zur selben Klassifikation gehören". Only the label changes: the slot, the
  severity and the sentence after the label stay as they were.

## Amendment 2026-10-28 — Accounts & depots: Delete always asks *(Sprint 21 pick Q6 = A, board `mockups/ux-design-2026-10-27/06-delete-confirm`; security review 2026-10-12, H17)*

Amends G1-A's row menu (Amendment 2026-09-26, "Delete asks only when it can
succeed").

- **Delete always asks once.** The row menu's Delete carries its native
  confirmation whatever the menu read when it opened, so no state switches
  the ask off; `test/invariants/destructive_confirmations_test.exs` pins it
  as an unconditional `data-confirm`.
- **The sentence follows what the menu saw.** A menu that saw a free account
  asks as before ("…has no bookings and no linked depot.", plus the bucket
  line). A menu that saw references claims nothing it cannot know: "Delete
  “Tagesgeld”? If the account still has bookings or a linked depot, the
  deletion is refused and nothing changes." — for a depot, "If the depot
  still has bookings, …". German: "„Tagesgeld“ löschen? Hat das Konto noch
  Buchungen oder ein verknüpftes Depot, wird das Löschen abgelehnt, und
  nichts ändert sich."
- **A referenced account's refusal follows the ask**: after OK, "Cannot
  delete" opens as before when references remain; when they are gone, the
  account is deleted, as asked.
- **A delete says so** (board 06, found while drawing 1): a successful
  delete puts "“Tagesgeld” deleted." („Tagesgeld“ gelöscht.) as a note in
  the page's inline result (`#accounts-result`), the stored name in
  `<bdi>`, as a merge reports its result; the row disappearing is no longer
  the only word.

## Amendment 2026-10-31 — The booking drawer books the one-amount cash kinds *(Sprint 21 pick N12 = A, board `mockups/ux-design-2026-10-09/03-history-drawer`; issues 1052 and 1206, the plan's D-6, α6)*

Amends Components → Booking drawer and the H2b amendment ("Edit on the
kinds the drawer does not book").

- **One drawer, the kind first.** The Typ select lists Kauf, Verkauf,
  Dividende, Zinsen, Einlage, Entnahme, Gebühren, Steuern, Steuererstattung
  — never a split (K10). A cash kind turns the same
  `dialog.detail-pane.booking-drawer` into the cash form, `#transaction-form`
  as before: Typ, Datum, Verrechnungskonto (a select, "Verrechnungskonto
  auswählen" first; the account fixes the currency, as the depot does for a
  trade, #473), Wertpapier where the kind names one — required for a
  dividend ("Wertpapier auswählen"), optional for interest, fee, tax and tax
  refund ("Kein Wertpapier"), absent for a deposit and a removal — then
  "Betrag (EUR)", paired with "Steuern (EUR)" for a dividend or interest as
  Stückzahl and Preis are paired; the label names the chosen account's
  currency, and reads plain "Betrag" until an account is chosen. The first
  four fields take full rows (`label:nth-child(-n + 4)`); a kind without
  taxes leaves the amount as the grid's fifth and last label, which takes
  the full row (`label:nth-child(5):last-child`). Notizen stands open below;
  the cash form has no "Kosten und Notiz" disclosure.
- **The direction line** (`.form-help[data-role="cash-direction"]`) under
  the fields says which way the cash moves, so a sign is never typed: "Wird
  Test-Cash gutgeschrieben." (dividend, interest, deposit, tax refund) or
  "Wird von Test-Cash abgebucht." (removal, fee, tax); before an account is
  chosen, "Die Währung wird durch das gewählte Verrechnungskonto bestimmt."
- **The sub line** of a new cash booking: "Bucht auf das gewählte
  Verrechnungskonto, in dessen Währung." An edit keeps the shared one
  ("Korrigiert die Buchung an Ort und Stelle; …").
- **Edit opens the same form prefilled.** The kind and the cash account are
  disabled controls (a different kind is a different booking; another
  account re-denominates the amount); the date, the amount, the taxes, the
  security and the note are corrected in place, and the server keeps the
  stored kind and account whatever a save carries. The help line
  `#booking-edit-help` states the limit with **Löschen…** as its remedy:
  "Art und Verrechnungskonto einer gebuchten Transaktion stehen fest; eine
  Buchung der falschen Art oder auf dem falschen Konto wird gelöscht und neu
  erfasst." The foot reads **Änderungen speichern** and **Abbrechen**.
- **An imported booking** carries one attention note at the top of the form
  (`data_note`, `data-role="booking-imported"`): "Diese Buchung stammt aus
  einem Import. Hier korrigiert, bleibt sie so: Ein erneuter Import
  derselben Datei bucht sie nicht noch einmal, und sind Betrag oder
  Steuern geändert, nennt die Import-Korrektur sie als von Hand
  bearbeitet." (ADR-0053 A11: only a changed figure is an edit — the cash,
  the price, the quantity, the fees or the taxes; a changed date, security
  or note is not.)
- **The refusal is the drawer's pair:** the field error under the amount
  ("muss größer als 0 sein", `aria-invalid`) and the page's result, a
  problem ("Betrag muss größer als 0 sein"); what was typed stays.
- **The sheet's foot stays at its edge.** Under 720 px the cash form (and a
  buy with its costs open) is taller than the 88 vh sheet, so
  `.booking-drawer__foot` is sticky at the sheet's bottom edge on the
  sheet's background, with a hairline above it, while the fields scroll
  (board 03, found while drawing 4). *Amended 2026-10-31 (#1052, #1206):*
  on the edge itself — its `bottom` is `calc(-16px - env(safe-area-inset-
  bottom, 0px))`, the sheet's bottom padding taken back, since the sticky
  edge is the padding edge; at `bottom: 0` it stopped 16 px above the edge
  at 390 px, and the help line and „Löschen…“ scrolled visibly under it.
- **The notes-only drawer now serves** a cash transfer, the deliveries, a
  security transfer, the balance snapshot, the split, and a cash kind
  stored in another currency than its account's (an API booking with its
  rate: correcting the amount alone would leave the rate stale; board 03,
  found while drawing 3). Its help line reads "…; die Oberfläche bucht
  Käufe, Verkäufe und Kontobuchungen, diese Art nicht. …".
- **No new money semantics:** the form writes through
  `Ledger.create_transaction/3` and `Ledger.update_transaction/3`, the
  functions the API uses; the tests pin each write against the API's answer
  for the same write (`booking_drawer_cash_kinds_live_test.exs`).

## Amendment 2026-10-31 — A closed trade whose lot has no leg in the sale's currency *(Sprint 21 pick N8 = A, board `mockups/ux-design-2026-10-09/09-money-states`; issue 1198, PR 1 α3; the ADR-0015 amendment of 2026-10-09, point 3)*

A closed trade is in its sale's currency, every lot it closes entering
through its own stored legs. A lot without the leg it needs (an import that
applied before a rate was stored, a lot or a sale priced in a third
currency, a lot booked in another account's currency) makes the trade
**unavailable**: never summed, named where it is read. The security's page
keeps the trade that happened; the aggregates keep the one exclusion shape
they already have (UX-DR25 clauses 1 and 2).

- **The security's Trades tab keeps the row** (`trades_tab_panel/1`). Ø Kauf,
  p. a., Realisierter G/V and "%" are the reason dash, #1089's anatomy and
  the zero-basis pattern (`td.trade-pa--na`, `data-role="trade-unconvertible"`,
  the dash muted and `aria-hidden`): its `title` reads "Ohne Umrechnung: Ein
  Kauf in EUR hat keinen Gegenwert in USD" (English "Not convertible: a buy
  in EUR has no figure in USD"), and a visually hidden sentence "ohne
  Umrechnung, ein Kauf in EUR ohne Gegenwert in USD" says it to the screen
  reader. Ø Verkauf, Tage and Stückzahl stay. The row is as tall as its
  neighbour.
- **Under 560 px** the phone row's result slot is a muted dash over "ohne
  Umrechnung" (English "not convertible"), one line, the hidden sentence
  beside it; the left half (dates, quantity · days) is unchanged.
- **The tab's note** leads "Abgeschlossene Trades (FIFO)", above the
  unmatched-sells note, as an `attention` data note
  (`#detail-closed-trades-unavailable`, `data-role="trades-unavailable"`),
  one sentence per lot that lacks its leg: "1 Trade ohne Umrechnung: Der
  Kauf vom 01.04.2025 ist in EUR gebucht und hat keinen Gegenwert in USD,
  der Währung des Verkaufs; Einstand und Ergebnis des Trades fehlen, und er
  zählt in keiner Summe. Abhilfe: ein Wechselkurs für den 01.04.2025 — das
  Nachladen der Wechselkurse unter „Alle Trades“ speichert ihn und leitet
  daraus den Gegenwert ab — oder der Gegenwert in USD an der Buchung." The
  remedy points at the backfill control under "Alle Trades"; the tab carries
  no control of its own. *Amended 2026-10-31 (#1198, the α closing act's
  UAT):* the security's page has no "Alle Trades" link, so the remedy names
  the control as the Cash flow page labels it: „… — „Historische Kurse
  nachladen“ unter Cashflow → „Trades“ speichert ihn und leitet daraus den
  Gegenwert ab — …“ (English "“Backfill historical rates” on Cash flow →
  “Trades” stores it …"). When #1150 relabels the button, the sentence
  quotes the new label. The Overview card keeps „unter „Alle Trades““: its
  own link carries that label. *Amended 2026-10-31 (#1198):* one sentence per
  trade, not per lot — a trade that closes several lots without their leg
  reads once, its lots counted and dated: "1 Trade ohne Umrechnung: 2 Käufe,
  die er schließt, vom 12.02.2025, 12.03.2025, haben keinen Gegenwert in
  USD, der Währung des Verkaufs; … Abhilfe: ein Wechselkurs für jeden dieser
  Tage — …" Before, such a trade read "1 Trade ohne Umrechnung" once per
  lot. Two lots of one day name their day once; the count stays the lots.
  *Amended 2026-10-31 (#1198; the ADR-0015 amendment of 2026-10-09, point
  3, a third currency):* a trade unavailable because a booking is priced in
  neither the security's nor its account's currency has no rate to fetch,
  so its sentence names that booking and its remedy is the booking itself —
  the sale: „1 Trade ohne Umrechnung: Der Verkauf vom 02.05.2025 ist in
  einer Währung bepreist, die weder die des Wertpapiers noch die seines
  Kontos ist (CHF); Einstand und Ergebnis des Trades fehlen, und er zählt in
  keiner Summe. Abhilfe: Währung oder Beträge der gespeicherten Buchung
  korrigieren.“; a lot priced in the sale's own currency: „… Der Kauf vom
  01.04.2025 ist in einer Währung bepreist, …“. The cells' title reads
  „Ohne Umrechnung: Der Verkauf ist in CHF bepreist, weder die Währung des
  Wertpapiers noch die seines Kontos“ / „Ohne Umrechnung: Ein Kauf in CHF,
  weder die Währung des Wertpapiers noch die seines Kontos“ (English "Not
  convertible: the sale is priced in CHF, neither the security's nor its
  account's currency" / "… a buy priced in CHF, …"). The page reads the
  sale's case off the security's bookings (a sell priced in neither the
  security's currency nor its account's), as `Ledger` flags it for the
  matcher; `unavailable_reason` stays `missing_settlement_leg`.
- **The Trades facet** (Income, `#realized-excluded`) and **the Overview
  card** (`data-role="trades-card-excluded"`) leave the trade out of the
  rows, the matrix and the three figures, and name it in the exclusion note
  they already have, in a reason sentence of its own beside the no-rate one,
  because the two remedies differ: the facet "1 Verkauf ist ohne Umrechnung
  — ein Kauf, den er schließt, hat keinen Gegenwert in der Währung des
  Verkaufs — und aus jeder Summe ausgeschlossen: Arbolia Inc."
  (`data-role="realized-excluded-missing-leg"`), the no-rate sentence
  `data-role="realized-excluded-no-rate"`; the card "1 Verkauf ohne
  Umrechnung — ein Kauf, den er schließt, hat keinen Gegenwert in der
  Währung des Verkaufs — fehlt bei den Trades: Arbolia Inc." followed by the
  existing pointer "Das Nachladen der Wechselkurse steht unter „Alle Trades“."
  when no no-rate sentence carries it already
  (`data-role="trades-card-excluded-missing-leg"`). The facet's note keeps
  the backfill control (`fx_backfill_control/1`), whose sentence says what
  the tab's remedy relies on *(amended 2026-10-31, #1196; board 09's
  strings, last row)*: „… Das Nachladen holt die historische EZB-Reihe
  einmalig, speichert jeden veröffentlichten Tag und leitet daraus die
  Gegenwerte ab, die importierten Käufen und Verkäufen fehlen; ein Tag, den
  die EZB nicht veröffentlicht hat, bleibt ausgeschlossen.“ The figures and
  the card's basis line count only the trades shown. No figure of the unavailable trade
  is converted. *Amended 2026-10-31 (#1198):* a name list that ends the
  sentence and whose last name ends in a full stop („Arbolia Inc.“) ends it
  once — „… ausgeschlossen: Arbolia Inc.“, never „Inc..“; in every reason
  sentence of the facet and the card.

## Amendment 2026-11-01 — One valuation rule on the figures, and a dividend's Brutto *(Sprint 22 R8, board `mockups/ux-design-2026-11-01-sprint22/02-figures` ① and ②; issues 1316, 1332, 1331; plan D-6, and the D-9 finding that rides R8; ADR-0010's amendment of 2026-06-10)*

ADR-0010 values a position without a quote at its own last trade price,
and every total already counted it that way. The rows under those totals
now take the same rule from the same function
(`Valuation.price_points/2`, which the holdings reads call), so a row and
its total cannot disagree, and the rows name the price's source.

**The cell note** (`.data-table td .cell-note`, new CSS, board ①): a
second line under a figure that says where it comes from or why it is
missing. It is `.contribution-table__note` lifted to any data-table cell:
`display: block`, 12 px, weight 500, `--color-text-muted`, `nowrap`. It is
words, never colour alone (UX-DR7).

**The security's Bestände tab** (`#detail-tab-panel-holdings`), top to
bottom:

1. The ⓘ „Kurs- & Währungsbeitrag“ pill, unchanged.
2. One row per depot. „Aktueller Wert“ is quantity × the price the
   valuation uses, in the security's currency. A trade-priced row carries
   the cell note „zum Handelspreis“ under its figure, and the cell's title
   names the price and its date („Kein aktueller Kurs: zum letzten eigenen
   Handelspreis von 19,20 EUR (14.03.2025) bewertet“). Its G/V, %, Kurs-
   and Währungsbeitrag are computed against that price like a quoted row's.
   A row with no price at all (no quote and no own trade) reads „—“ with
   the cell note „kein Preis“.
3. The „Gesamt“ row sums the valued rows' values and the P&L of the rows
   that carry one. With no valued row it reads „—“, never „0,00“.
4. Under the table, when a row has no price, one **attention** data note
   (`data-role="holdings-unvalued"`, `.detail-holdings-unvalued`, a
   `--space-3` gap above) names the rows the total leaves out, UX-DR25:
   „1 Position fehlt in der Summe — für dieses Wertpapier ist kein Preis
   bekannt (kein Kurs und kein eigener Handel): Demo Depot (5 Stück).“

*Amended 2026-12-12 (Sprint 40 S3, issue 1528, R-024; board
`mockups/ux-design-2026-12-12-sprint40/02-depot-ohne-einstand`, ① A, adopted
by the planning PR's merge; ADR-0047's amendment of 2026-12-12):* the
„Gesamt“ row no longer sums the rows itself. It prints the Ledger's total
for the security (`Ledger.security_holdings/2`), the one the „Übersicht“
tab prints (below, under the reading surface), so the two tabs cannot
disagree. The anatomy above changes in three places:

- **A row without a cost.** A depot whose holding has a price but no cost
  in the security's currency (bought in euros with no dollar amount and no
  stored rate on the booking day) keeps its value and reads „—“ under
  „Ø Kosten“, „Unrealisierter G/V“ and „%“, as before. Board 02's world:
  Depot Nord 10 at 100,00 USD, value 1.100,00 USD, +100,00, +10,0 %;
  Depot Süd 10, „—“, 1.100,00 USD, „—“, „—“.
- **The „Gesamt“ row** (`data-role="holdings-total-value"`,
  `data-role="holdings-total-pnl"`, `data-role="holdings-total-pct"`): the
  value counts the
  rows with a price (2.200,00 USD), the result the rows with a price and a
  cost (+100,00), and the **„%“ cell now carries the total's percent**
  over the cost of those rows (+10,0 %), in the row's form: sign colour,
  one decimal, and the reason dash „Keine Rendite: keine Kostenbasis“
  (`.trade-pa--na`, its title and its visually hidden sentence) where a
  result stands on no cost. With no row that has a cost the result and
  its percent read „—“ and the note below still stands.
- **A second attention note** under the table, after the note for rows
  without a price and in its form (`.detail-holdings-unvalued`,
  `AppShell.data_note` with `clamp`, UX-DR25: count and names beside the
  figure): `data-role="holdings-no-cost"`, „1 Position fehlt im
  unrealisierten Ergebnis — für sie ist kein Einstand in USD herleitbar:
  Depot Süd.“ (English "1 position is missing from the unrealised result —
  no cost in USD can be derived for it: Depot Süd."; plural „2 Positionen
  fehlen …“). It names only rows with a price, so a row without one is
  named once, in the first note. More than three depots read as three
  names and the rest counted: „Depot A, Depot B, Depot C und 2 weitere“
  (English "… and 2 more"; the plan's D-4).

**Wealth's Positionen table** (`#holdings-positions-table`):

- The basis line reads „Eine Zeile je Depot und Wertpapier, bewertet zum
  zuletzt gespeicherten Kurs oder, ohne Kurs, zum letzten eigenen
  Handelspreis. Marktwert in EUR, wie ihn die Summe zählt.“ The currency is
  the page portfolio's base currency.
- „Letzter Kurs“ is the price the valuation uses, in the security's
  currency. A trade-priced row carries the cell note „Handelspreis ·
  14.03.2025“. A row with no price reads „—“ with „kein Preis · nicht in
  der Summe“.
- „Marktwert“ is the **base-currency** figure the total sums: the view
  valuation's own `market_value` for the same depot and security, a USD
  row converted at the latest stored rate, suffixed with the base currency
  (D-9: it was the security's currency, so a USD row never added up to the
  EUR total). Until the valuation lands, a row already in the base
  currency reads its own value and any other reads „—“.
- „G&V“ stays in the security's currency with its suffix, as „Ø Kosten“
  and „Letzter Kurs“ do; the agent's holdings read is in that currency too.
- Every cell carries `data-column` with its column key. The phone rows
  (quantity only) do not change.

*Amended 2026-11-02 (Sprint 23 R4, issue 1369; plan D-4; board
`mockups/ux-design-2026-11-02-sprint23/02-money` ①b):* the open lots and
the sell preview take the same rule from the same function
(`Ledger.list_trades_for_security/2` and `sell_consumption_preview/3` read
`Valuation.price_points/2`), so a trade-priced security no longer reads
„—“ there while its Bestände tab shows a value. No new CSS.

- **The security's Trades tab, „Offene Positionen (FIFO)“**
  (`#detail-tab-panel-trades`): „Letzter“ (`data-role="lot-latest-price"`)
  is the price the holdings use, in the security's currency. A
  trade-priced lot carries Wealth's cell note „Handelspreis · 14.03.2025“
  (the same msgid) under its figure; a quoted lot carries none, as before.
  Unrealisierter G/V, %, Kurs-, Währungsbeitrag and Gesamt (Basis) follow
  that price like a quoted lot's: Helios, bought 15 at 18,00 and 5 at
  19,20, reads +18,00 (+6,7 %) and 0,00 (0,0 %). A lot with no price at
  all reads „—“ with no note, its „%“ the reason dash.
- **The sell preview** (`#sell-lot-preview`): with no price typed, the
  preview is priced at the same price. Its hint
  (`data-role="preview-price-hint"`, `.form-help`, above the lot table)
  names the source: a quote keeps „Bepreist zum zuletzt gespeicherten
  Preis: 130,00.“, a trade price reads „Bepreist zum letzten eigenen
  Handelspreis: 19,20 (14.03.2025).“ (English "Priced at the last own
  trade price: 19.20 (2025-03-14)."), the price by the stored-figure rule,
  the date by `Format.date/1`. A typed price carries no hint. Selling 5
  Helios reads Bruttogewinn +6,00 EUR on the lot and in Gesamt.

**The security's Transaktionen tab, Brutto** (board ②): a dividend's or an
interest booking's Brutto is Income's gross, the cash credited plus the
tax withheld (`Income.gross_of/1`): 7,50 cash with 1,98 tax reads 9,48.
It is in the cash account's currency. A trade's Brutto is unchanged. No
new string and no CSS.

## Amendment 2026-11-01 — Import preview: rows already imported into another portfolio *(Sprint 22 pick Q2 = A, board `mockups/ux-design-2026-11-01-sprint22/03-drawer-import` ②; issue 1313, R4; the ADR-0050 amendment of 2026-11-01)*

The Imports page books into the default portfolio (ADR-0024), and the
content hash names the portfolio, so a file first imported into another
portfolio (by an agent, a script, or before the default changed) is new on
the page by its hash. The preview reads the hashes of every portfolio and
holds such rows back by default. Built in `PortfolixirWeb.ImportsLive`
(`held_back_group/1`).

- **One group per other portfolio, at the head of the preview.** Under the
  format line (and the nothing-to-import note when there is one), before
  the cards: one `attention` data note per portfolio
  (`data-role="held-back"`, `data-portfolio` its id), never one per row.
  The note's body is a collapsed `.perf-table-disclosure`
  (`data-role="held-back-group"`, closed by default), whose summary is the
  one sentence: „Bereits im Portfolio „Anleihen“ importiert: 4 Einträge —
  nicht übernommen“ (English "Already imported into portfolio “Anleihen”:
  4 entries — not taken over", `ngettext`; the name is stored text, isolated).
  Opened, it lists the group's rows in a `.data-table` inside its
  `.data-table-wrapper` (UX-DR15): Datum, Art, Konto · Wertpapier ("Account
  · security", the file's account name and, where the row names one, its
  security, joined by „ · “), Betrag (`.num`, signed by the side the cash
  moves, the file's currency after it). The rows are one tap away; nothing
  is hidden that a row list would show.
- **One switch per group, under the disclosure.** A `.mapping-remember`
  block (`data-role="held-back-include"`): a checkbox „Trotzdem übernehmen“
  ("Take over anyway"), off by default, and its consequence in `<small>`:
  „bucht die 4 Einträge ein zweites Mal, in „Hauptportfolio“; „Anleihen“
  behält seine.“ ("books the 4 entries a second time, in “Hauptportfolio”;
  “Anleihen” keeps its own."). The switch takes the whole group or nothing,
  so a fragment of a history is never copied. It belongs to the apply form
  (`form="pp-import-apply"`, field `include_portfolio[<id>]`, a hidden
  "false" before it), so a change recounts under the choice like any
  mapping change (#1180's cue) and the confirm sends it.
- **The mapping rows count the held-back bookings as their own segment.**
  First in `.mapping-count`: „4 Buchungen in „Anleihen“ importiert“
  ("4 bookings imported into “Anleihen”"), or, when several groups are held
  back, „… in einem anderen Portfolio importiert“; then the existing
  segments. A row whose bookings are all held back reads „… · **nichts
  anzulegen**“ and gives way to „Keine Zuordnung nötig: …“ (#1168), as an
  already-imported row does. Switched on, the group's rows count new again
  and the selects come back.
- **The done page** names each held-back group in the preview's sentence,
  one muted line per portfolio under the created and skipped counts
  (`data-role="held-back-result"`).
- **Not drawn, decided here.** The nothing-to-import note does not count
  held-back rows: they are not booked here at all, and the group says so in
  its own words. The cards and „Anzahl pro Art“ keep counting the file.

## Amendment 2026-11-01 — Import preview: a refused row whose booking already exists *(board `mockups/ux-design-2026-11-01-sprint22/03-drawer-import` ③; issue 1219, R3; ADR-0053's note of 2026-11-01)*

A row the import refuses with a remedy (ADR-0053 A8: a delivery or a
transfer with a tax refund; A9: a JSON row with a negative fee unit) used
to carry that remedy, „… von Hand buchen“, even when the booking it asks
for already exists: entered by hand after an earlier drop, or imported
from an export that drifted since. The preview now finds that booking by
its figures (`Portfolixir.Imports.RefusedMatch`) and names it. Built in
`PortfolixirWeb.ImportsLive` (`shown_row_errors/1`, `booked_message/1`).

- **Where.** The parser-warnings note (`#parser-warnings-box`, the copyable
  `<pre>`), the row's own line; nothing else of the preview moves. Plain
  text, because the box is copied as it reads: the booking is named in
  words, never linked.
- **The sentence.** The refusal's reason as before, then, where the remedy
  stood, „— bereits gebucht: <Buchung>. <nicht noch einmal>“ ("— already
  booked: <booking>. <do not … again>"). `<Buchung>` joins with „, “ what
  the booking is: „Kauf vom 03.03.2026“ (its kind label, `Format.date`),
  the security's name, „10 Stück“ (`Format.exact`), the cash it moves on
  its account, signed, „-1.003,00 EUR auf Test-Cash“ (a cash transfer
  „1.003,00 EUR von A auf B“, a delivery „im Depot X“, a security transfer
  „von X nach Y“), and its provenance, „von Hand erfasst“ or „importiert“.
  The tail names the row's object: „Den Verkauf nicht noch einmal buchen.“,
  „Die Buchung nicht noch einmal erfassen.“, „Die Einlieferung …“ and so on.
  „bereits gebucht“ is the existing msgstr of "already booked".
- **Two or more matches** (same day, equal figures) are all named, joined by
  „; “, after the correction section's own words, „2 gespeicherte Buchungen
  passen: …“; none is chosen, so the row never names the wrong one.
- **No match keeps the remedy**, word for word (board 03 ③, entry 14).
- **The done page's refused-rows list** reads the same sentence: the row
  was not imported, and it says why not again.
- **Not drawn, decided here.** A row A5 refuses (a credit that nets to
  nothing) keeps its remedy: its by-hand booking moves a cash the file does
  not state, so a match by the remaining figures could name another booking
  of the same day.

## Amendment 2026-11-01 — Income's figures in their own currency, the converted net beside them *(Sprint 22 R9, board `mockups/ux-design-2026-11-01-sprint22/02-figures` ③; issues 1274 and 1293; the D-9 finding "Je Position needs one row per payment currency")*

A money figure stands under the currency it is in. Income's two row
tables printed a converted payment's base-currency figures beside a
„Währung“ column that named the payment's own currency, so a USD dividend
read „11,04 · 1,66 · 9,38 · USD“ in euros. The column is now true for the
figures beside it, and the one converted figure has a labelled column of
its own: a column, not a suffix, because it is also the figure the totals
sum.

**The drilled year's payments** (`#income-detail`, behind „Daten als
Tabelle“), left to right: Datum, Typ, Wertpapier (or „Zinsen“), Brutto,
Steuern, Netto, Währung, „Netto (EUR)“.

- Brutto, Steuern and Netto are the payment's own figures, in the cash
  account's currency, which „Währung“ names: 125,00 · 25,00 · 100,00 ·
  USD.
- „Netto (EUR)“ (msgid „Net (%{currency})“, the portfolio's base
  currency) is the converted net, at the stored rate on or before the
  payment's date: 80,00 at 1 EUR = 1,25 USD.
- A payment no rate converts (K07) keeps its own figures and reads „—“
  with the cell note „ohne Umrechnung“ (`.data-table td .cell-note`, R8's
  rule) in „Netto (EUR)“, never a converted figure (UX-DR25 clause 2).
- The purpose line reads „Jede Zahlung des Jahres mit Brutto, Steuer und
  Netto in ihrer Währung, das Netto auch in EUR.“

**„Je Position“** (`#income-positions`) takes the same shape: Wertpapier,
Währung, Brutto, Einbehaltene Steuer, Netto, „Netto (EUR)“, Zahlungen,
Letzte Zahlung. „Währung“ is the payment's currency, no longer the
security's, so a position paid in two currencies has **one row per
currency** (a USD security paid into a USD and a EUR account has a USD row
and a EUR row). A payment no rate converts is in no row, as it is in no
total; the attention note above the annual overview names it. When every
payment lacks a rate, the table's empty state says so instead of „noch
nichts gebucht“: „1 Zahlung konnte nicht nach EUR umgerechnet werden, daher
hat keine Position einen Betrag — der Hinweis oben nennt sie.“
„Top-Beiträge“ keeps its base-currency figures and ranks **securities**: a
security's rows of every payment currency are summed into one entry.

**A year of unconverted payments** (issue 1293) keeps its year: its bar
label reads „—“, titled „2 Zahlungen ohne Umrechnung — in keiner Summe“
(never a bare „0,00“, which reads as a year without income), and drills
like any other, and the drilled table lists
its payments with „ohne Umrechnung“. The attention note names a payment
that names no security as „Zinsen“ beside the securities of its currency:
„Betroffene Währungen: USD (Harborline Freight Inc, Zinsen).“ No new CSS.

## Amendment 2026-11-01 — The booking drawer opens a row in the currency it is stored in, and the sell preview reads like the history *(Sprint 22 R10, board `mockups/ux-design-2026-11-01-sprint22/03-drawer-import` ①; issues 1335, 1337, and the D-9 finding that rides R10; ADR-0015's amendment of 2026-11-01)*

Amends the cross-currency settlement amendment of 2026-09-24 ("Shown only
when it is required") and Components → Booking drawer.

**A buy or sell stored without its settlement amount, in another currency
than its security's** (an import made before issue 1196, with no hub rate
for its day), opens in its stored currency. The edit drawer, top to bottom:

1. Depot and security, unchanged.
2. Quantity and price on one row. The price label names the **stored**
   currency, „Preis (EUR)“, and the input carries the stored digits („80“),
   as on any row (issue 869).
3. No `fieldset.settlement-fieldset`. The derived-currency line reads
   „Währung: EUR“ (the stored currency), never „Preis in USD · Geld in
   EUR“.
4. One **note** data note (`data-role="legless-booking"`, `AppShell.data_note`
   with `:note`): „In EUR gebucht — das Wertpapier notiert in USD, und diese
   Buchung hat noch keinen Gegenwert in USD. Speichern lässt sie in EUR.“
   When the rate backfill can derive the legs (the row is in its cash
   account's currency and carries none of the three legs), a second
   sentence names the remedy where it lives: „Den Gegenwert leitet
   „Historische Wechselkurse nachladen“ unter Cashflow → „Trades“ ab.“ A row
   that carries a rate but no amounts gets the first sentence only, because
   the backfill never rewrites a row that carries a leg.
5. „Kosten und Notiz“ and the foot, unchanged.

**Behaviour.** A save corrects quantity, price, fees, taxes, date, the note,
the security and the depot in the stored currency, and sends no settlement
field. The server holds the fact, not the form: the stored currency and the
mode come from the row being edited, so a form that drops the hidden mode
or types a settlement amount still saves in the stored currency. Once the
backfill has stored the legs, the row opens as the importer's
account-currency form (the 2026-09-24 amendment's "importer's form is left
alone"), without the note.

**The sell preview's lot table** (`#sell-lot-preview-table`):

- The quantity reads in its own scale under the page's separators („2,5“),
  and the Kaufpreis by the history's stored-figure rule, its stored digits,
  at least two („24,00 EUR“, „26,40 EUR“). The latest-price hint and the
  shortfall alert take the same two rules.
- **It fits the drawer** (D-9's finding): the table opts out of the
  wrapper's `min-width: max-content` (`min-width: min-content`), its
  headings wrap and hyphenate in the page's language, its cells take 6 px a
  side, and a figure keeps its currency on its line (`nowrap`), so
  Bruttogewinn stays in view at the drawer's 380 px. The seven columns of a
  cross-currency preview still scroll inside the wrapper.

## Amendment 2026-11-02 — Explanations behind a section ⓘ, data notes clamped and collected *(Sprint 22 Lane I; idea I1, variant R adopted by the owner on 2026-11-01; board `mockups/ux-design-2026-11-01-sprint22/01-i1`, pick Q1 adopted as recommended; issues 1351, 1350, 1336, 1342)*

A section's **method sentences** (how a figure is computed, what a term
means, what a control does) leave the page and sit in one ⓘ beside the
section's heading. The **basis clauses** (view, period, currency, as-of,
gross/net, the set of rows, a threshold) stay visible as the basis line
(UX-DR11). **Data notes** clamp to two lines (three under 560 px) and,
where two or more attention or note items share a block, fold into one
line with their counts. **Problems** always stay visible and lead their
block. UX-DR11, UX-DR17 and UX-DR25 stand; this amendment says how each
reads under the clamp and the fold.

### The classification rule — per text, not per CSS class

`.hint`, `.muted` and `.summary-basis` carry all four classes today, so a
text is never moved by its class. The tests run top to bottom and the
first that holds decides. Anything inside a table, a row, a form's field
help, a dialog or a disclosure's own body is out of scope and does not
move.

| Class | Test | What the build does |
|---|---|---|
| **Problem** | A data note at severity problem (UX-DR17). | Always visible: it never folds and it leads its block. It clamps like every note, with „mehr“ where the text is cut. |
| **Basis clause** | Names a parameter the figure was computed with: view, period or window, currency, as-of or computed-at, gross/net, the set of rows or depots, a threshold. It would read differently if the operator chose another parameter, not if the data changed. | Stays as the basis line. A clause that mixes a parameter with a method word stays whole. |
| **Data fact** | Changes when the stored records change: a count, a name, an amount, a record's date, a yes/no. | Inside a data note, it clamps. The note folds when two or more attention/note items share a block, **unless it names rows left out of a total** (UX-DR25): then it only clamps and keeps its count in its first line (Q1, correction 1). Outside a note, it stays where it is. |
| **Method sentence** | True on any instance with any data: how a figure is computed, what a term means, what a control does. | Moves into the section's ⓘ: the heading's, or the facet's where the section has no heading of its own. **Exception:** a sentence inside a note that says why its remedy can or cannot act stays in the note (UX-DR25 clause 3) and clamps with it. |

Two more corrections of Q1 hold for every note: **a note's remedy control
stays visible under the clamp** (the text clamps, the button or the
disclosure below it does not; UX-DR17 clause 3), and the classification is
made text by text, never by the prototype's clause length (a 42-character
cut would have hidden Fällig's set and window and the drift threshold).

**UX-DR25 under the clamp:** a note that names excluded rows keeps every
count in its first line, so every count is always visible; the names are
one tap away („mehr“). A note naming two or more groups or reasons leads
with all their counts („Nicht in der Summe: 3 Verrechnungskonten,
1 Position ohne Preis, 2 Positionen ohne Wechselkurs.“), then each group
with its names (Sprint 22 closing act). It never folds.

### Wealth → Bestände, text by text

| Text (German UI) | Where | Class | Outcome |
|---|---|---|---|
| „Eine Ansicht grenzt jede Kennzahl … nicht als Summe gelesen werden.“ | view switcher ⓘ | method | already behind its ⓘ; the ⓘ becomes a popover (#1350) |
| „Standard-Ansicht“ | view switcher, `[data-role=default-view-marker]` | data fact | stays |
| „Eingegrenzt auf Ansicht: …“ | view switcher, `[data-role=active-view]` | basis (view) | stays |
| „Die gewählte Ansicht existiert nicht mehr …“, „Die gewählte Klassifikation existiert nicht mehr …“ | page head, status | data fact | stays |
| „Diese Ansicht trifft keine Konten …“ | page head, `[data-role=view-matches-nothing]` | data fact with its remedy | stays |
| TTWROR, IRR, Cashquote, Eingesetztes Kapital, Vermögens-Multiplikator | KPI cards' ⓘ | method | already behind their term ⓘ; unchanged |
| „11 gehaltene Positionen werden zum letzten Handelspreis bewertet …“ | Datenqualität, `dq-trade-priced` (note) | data fact | clamps, folds |
| „2 gehaltene Positionen werden mit Kursen bewertet, die älter als 7 Tage sind …“ | Datenqualität, `dq-stale-priced` (attention) | data fact | clamps, folds |
| „Buchungen mit Datum vor 1970 (…) werden am ersten plausiblen Tag angewendet …“ | Datenqualität, `dq-suspect-dates` (attention) | data fact | clamps, folds |
| „Eine gehaltene Position hat gar keinen Preis und fehlt in den Summen: …“ | Datenqualität, `dq-no-price` | data fact, names excluded rows | clamps, never folds |
| „2 gehaltene Positionen haben einen Preis, aber keinen gespeicherten Wechselkurs …“ | Datenqualität, `dq-missing-fx` | data fact, names excluded rows | clamps, never folds; „Wechselkurse synchronisieren“ stays visible |
| „3 Verrechnungskonten zählen nicht in die Summen …“ | Datenqualität, `dq-unvalued-cash` | data fact, names excluded rows | clamps, never folds; its sync button stays visible |
| negative holdings, two scales (both directions), quotes that do not match their bookings | Datenqualität, the four problem notes | problem | lead the block, clamp, never fold |
| „Bis zu zwei Benchmarks — die ersten beiden angekreuzten gelten.“ | Performance, the benchmark picker | field help | out of scope, stays |
| „Benchmarks werden nur in der Ansicht % (TTWROR) gezeichnet …“ | Performance, `[data-role=benchmark-value-hint]` | basis (the chart's mode; UX-DR26) | stays |
| „02.11.2025 – 02.11.2026 · berechnet …“ | Performance, `[data-role=performance-basis]` | basis | stays |
| „Zusammensetzung per heute — die aktuelle Bucket-Zuordnung der Ansicht …“ | Performance, `[data-role=composition-label]` | basis (view, as-of), mixed | stays whole |
| „Start-/Endwert, Rendite und Flüsse je Zeitraum — der Chart, zusammengefasst.“ | Performance, inside „Daten als Tabelle“ | a disclosure's own body | out of scope, stays |
| „Beitrag = Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten“ | Beitrag je Position, `[data-role=contribution-basis]` | method | **moves** into the ⓘ beside „Beitrag je Position“ |
| „je Position in EUR, einschließlich der Währungsbewegung“ | the same line | basis (currency) | stays as the basis line |
| „Anfangswert: der Schluss des Vortags“ | the same line | method | **moves** |
| „Positionen und Restposten ergeben genau das Ergebnis im Zeitraum; Einzahlungen und Entnahmen sind kein Ergebnis“ | the same line | method | **moves** |
| „4 Positionen zählten an einigen Tagen des Zeitraums null: …“ | Beitrag je Position, `contribution-unvalued` | data fact, names excluded rows | clamps, never folds |
| „am Ende nicht mehr im Bestand“, „zu Beginn nicht im Bestand“ | Beitrag je Position, row text | inside a row | out of scope, stays |
| „Eine Zeile je Depot und Wertpapier, bewertet zum zuletzt gespeicherten Kurs … Marktwert in EUR, wie ihn die Summe zählt.“ | Positionen, `[data-role=positions-basis]` | basis (the set of rows, currency), mixed | stays whole |
| „Salden auf Konten & Depots setzen“ | Barbestand, a link | a control | stays |
| „Die Benchmark nannte ein Wertpapier, das … zusammengeführt wurde; …“, the page's load error | Performance and the page head: inline results with their dismiss | an action's or a load's answer (UX-DR17, the inline result) | out of scope, stays |

### Übersicht, text by text

| Text (German UI) | Where | Class | Outcome |
|---|---|---|---|
| „Nicht in der Summe: 3 Verrechnungskonten ohne Wechselkurs zu EUR — …“ | value card, `wealth-card-excluded` | data fact, names excluded rows | clamps, never folds; „Details in Vermögen →“ stays visible |
| „Ansicht Alles · Rendite über 1J bis … · in EUR · Kurse: …“ | KPI strip, `[data-role=kpi-strip-basis]` | basis | stays whole; it already ends in its own ⓘ |
| „1 Verkauf ohne gespeicherten Wechselkurs … Das Nachladen der Wechselkurse steht unter „Alle Trades“.“ | Abgeschlossene Trades, `trades-card-excluded` | data fact, names excluded rows; the pointer to the remedy stays in it | clamps, never folds |
| „Die 5 zuletzt abgeschlossenen“ · „Ergebnis in EUR“ · „FIFO über alle Depots, unabhängig von der Ansicht“ | Abgeschlossene Trades, `[data-role=trades-card-basis]` | basis (set, currency, depots) | stays as the basis line |
| „p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst“ | the same line | method | **moves** into the ⓘ beside „Abgeschlossene Trades“ |
| „Ansicht Alles · Plan „Plan“ auf … · Kategorien, die mehr als ±5 pp von ihrem Soll-Gewicht abweichen.“ | Ziel-Abweichungen, `[data-role=attention-explainer]` | basis (view, plan, threshold) | stays |
| „Datierte Fakten zu jedem Wertpapier im Katalog — gehalten oder nicht —, die in den nächsten 30 Tagen anstehen.“ | Fällig, `[data-role=upcoming-basis]` | basis (set, window) | stays |
| „Ein als Zeitraum oder Monat angegebener Termin gilt als fällig, sobald …“ | the same line | method | **moves** into the ⓘ beside „Fällig“ |
| „29 Wertpapiere im Katalog ohne Kurs seit 7 Tagen · …“ | Datenqualität, `[data-role=data-quality-line]` | problem (or the line's highest severity) | clamps, stays visible |

### Cashflow, text by text (all four facets)

| Text (German UI) | Where | Class | Outcome |
|---|---|---|---|
| „Beträge in EUR · …“ (each facet) | `[data-role=facet-basis]` | basis | stays; it already ends in the facet's ⓘ |
| the facet's composition („Im Ledger gebuchte Dividenden …“, „Realisierte Gewinne und Verluste …“, „Eingezahltes und entnommenes Geld …“, „Die Gebühren- und Steuer-Nebenbeträge …“) | the facet's ⓘ | method | already behind the facet's ⓘ; unchanged |
| „1 Zahlung konnte nicht umgerechnet werden … Betroffene Währung: …“ | Erträge, `income-excluded` | data fact, names excluded rows | clamps, never folds; the backfill button stays visible |
| „Die tägliche Synchronisation der Wechselkurse kann einen vergangenen Tag nicht nachtragen. …“ | inside each backfill note | method, says why the remedy can act | **stays in the note** (the exception) and clamps with it |
| „Jahr × Monat, Dividenden und Zinsen getrennt — die Chartdaten ohne das Chart.“, „Dieselben abgeschlossenen Trades, nach Jahr und Monat aggregiert.“ | a disclosure's own body | out of scope | stays |
| „netto 120,00“ | Erträge, Top-Beiträge | inside a row | out of scope, stays |
| „1 Verkauf konnte nicht konvertiert werden …“ | Trades, `realized-excluded` | data fact, names excluded rows | clamps, never folds; the backfill button stays visible |
| „2 Verkäufe haben für ihre ganze Stückzahl oder einen Teil davon keinen zugeordneten Kauf …“ | Trades, `realized-unmatched` | data fact, names excluded rows | clamps, never folds; „Die 2 Verkäufe“ stays visible |
| „Einlieferungen eröffnen keinen Lot“ | Trades, `[data-role=trades-basis]` | method | **moves** into the facet's ⓘ, under its text |
| „Gebühren und Steuern in Einstand und Erlös“ · „Erträge während der Haltedauer nicht enthalten“ | the same line | basis (gross/net) | stays as the basis line |
| „p. a. erst ab 365 Tagen Haltedauer und nur, wo ein Zinssatz die Zahlungen löst“ | the same line | method | **moves** into the facet's ⓘ |
| „2 Zahlungsströme konnten nicht konvertiert werden …“ | Flüsse, `flows-excluded` | data fact, names excluded rows | clamps, never folds; the backfill button stays visible |
| „… Kostenposten konnten nicht konvertiert werden …“ | Kosten, `costs-excluded` | data fact, names excluded rows | clamps, never folds; the backfill button stays visible |

### Texts that carry data facts and must NOT move

Scanned on every page of the review seed (board 01). Each stays where it
is, whatever its CSS class:

| Text | Where |
|---|---|
| „Wieder eingespielt? Ja“ | Snapshots, comparison: `small.hint[data-role=cost-recovery]` |
| „Buy-and-hold der am 03.08.2026 eingefrorenen Bestände: 47.301,57 → 47.834,43 EUR“ | Snapshots, comparison: `small.hint` |
| „netto, alle Kosten enthalten“, „Gebühren und Steuern auf Handelsgeschäfte ausgenommen“ | Snapshots, comparison: the basis of a stat |
| „31.12.2025 · Steuerjahr 2025 · erfasst · Erfasst von: Agent“ | Steuern, recorded statements: `span.hint` |
| „Steuerfreier Verkaufsspielraum bei diesem Institut: 0,00.“ | Steuern, recorded statements: a figure in `p.summary-basis` |
| „Freistellungsauftrag 640,00 von 1.000,00 verbraucht · Stand 31.12.2025 · …“ | Steuern, budget: `[data-role=budget-basis]` |
| „netto 120,00“ | Cashflow, Erträge, Top-Beiträge: `span.muted` |
| „Standard-Ansicht“ | Vermögen, view switcher: `[data-role=default-view-marker]` |
| „Σ Soll oberste Ebene: 105,0%“ | Allokation: a figure in `[data-role=allocation-basis]` |
| „Broker Nord Verrechnung, Broker Süd Verrechnung, …“ | Ansichten, Buckets: the account names in `[data-role=assignment-basis]`; its first sentence is a method sentence |
| „Anlageklasse Fonds“ | Wertpapier, Überblick: `[data-role=overview-basis]` |
| „am Ende nicht mehr im Bestand“, „zu Beginn nicht im Bestand“ | Vermögen, Beitrag je Position: row text |

**This sprint builds Wealth (Bestände), Overview and Cash flow** (the plan's
shrink order, item 3). The other pages — Wealth's Allokation tab, the
security detail, Snapshots, Taxes, Views and the rest — follow in Sprint 23
under the same board and this rule; their texts are classified when their
page lands.

### Anatomy, as built

- **⑥ The view switcher's ⓘ** (#1350): `details.view-switcher__help` is
  also `metric-tooltip metric-tooltip--inline`, so its panel floats over
  the page like every other ⓘ panel instead of laying its text out as a
  paragraph that pushed the KPI cards down. It takes no inline margin of
  its own (`.view-switcher__help.metric-tooltip { margin-left: 0 }`); the
  switcher's gap spaces it. Its summary keeps the accessible name „Über
  Ansichten“ and the coarse-pointer 44 px ring (issue 1164).
- **⑦ An ⓘ panel stays inside the viewport** (#1336): one capture
  listener on the document places every `details.metric-tooltip` when it
  opens, by pointer or keyboard. The panel opens upward, as before, unless
  its top would be above the viewport; then it opens below
  (`data-place="below"`: `top: calc(100% + 0.4rem); bottom: auto`). It is
  then shifted so that both of its edges stay 1 rem inside the viewport's
  width (`--tip-shift`, `0px` on `.metric-tooltip` until the client sets
  it, read by every panel as `translate`), whichever edge
  it is anchored to. A LiveView patch strips attributes the server did not
  render, so an observer puts the measured placement back while the panel
  is open. Measured at 390 px on the review seed: Cash flow's Trades and
  Flows panels open below and end at x = 374, 16 px inside the screen.
  *Amended in Sprint 29's PR 2 closing act (board
  ux-design-2026-11-12-sprint29/06 ⑬):* a section's ⓘ on its basis line
  (`.summary-basis`, `.detail-tab-hint`) opens **below** its line, so it
  never covers the sentence it belongs to, and above only where the window
  (or the box that clips it) has no room below.
- **⑧ Escape closes an ⓘ** (#1342, no picture): one capture listener on
  the document answers Escape whose target is inside an open
  `details.metric-tooltip`. It closes that ⓘ and returns the focus to its
  summary, and it consumes the key, so an ⓘ inside a drawer or a dialog
  closes alone.
- **⑧ The import picker's live region** (#1342, no picture): the H45
  security picker carries one `role="status"` region
  (`[data-role=remap-status]`), present before any search. A search with
  hits puts „1 Wertpapier passt.“ / „4 Wertpapiere passen.“ into it for
  assistive technology only (`.visually-hidden`; the cards show the hits);
  a search with none puts the visible „Kein Wertpapier passt.“ into it. At
  rest, and while it holds only the count, the region leaves the picker's
  grid flow (`position: absolute`), so it adds no row and no gap.
- **① The section's ⓘ** (`AppShell.section_info/1`): one
  `details.metric-tooltip.metric-tooltip--inline.metric-tooltip--section`
  (`data-role="section-info"`) beside the section's heading, its summary
  „ⓘ“ named „Zu diesem Abschnitt“, its `p[role="tooltip"]` holding the
  section's method sentences one per line (`<br>` between them). The
  heading and the ⓘ sit in `div.section-title`, a flex row with the
  `--space-1` gap, so the heading stays a pure heading. The section's panel
  is 26 rem wide (`max-width: calc(100vw - 2rem)`); a term's ⓘ keeps
  18 rem. A facet whose basis line already ends in an ⓘ takes its moved
  sentences there instead, under its text after a blank line.
- **③ The clamped data note** (`AppShell.data_note` with `clamp`, the
  `NoteClamp` hook): the note's text sits in `.data-note__text`, clamped to
  two lines (three under 560 px; `-webkit-line-clamp`), and its remedy
  controls (`:actions`) in `.data-note__actions` below it with the
  `--space-2` gap, never under the clamp (pick Q1, correction 2). A
  `button.link-button.data-note__more` follows the body at the note's end
  (12 px, the note's ink, aligned to its last line); it is `hidden` until
  the hook measures a cut, so „mehr“ appears only where the text is cut;
  the hook writes its label from `data-more` / `data-less`, so the
  server's button is empty and a note's text reads as its sentence alone.
  Pressed, it reads „weniger“ (`aria-expanded="true"`, `aria-controls`
  naming the text) and the note shows its text whole
  (`[data-expanded]`). The hook measures again when a fold around the note
  opens and when the note's box changes size (a `ResizeObserver`: a
  window resize, the page's scrollbar appearing), and re-applies its state after each
  patch. A clamped note needs its `id`. A note that names rows left out of
  a total keeps every count in its first line — with two or more groups or
  reasons, a lead naming all their counts — so under the clamp every count
  stays visible and the names are one tap away (UX-DR25).
- **④ Folded notes** (`AppShell.data_note_fold/1`): two or more attention
  or note items in one block fold into one `details.data-note-group`
  (`data-role="folded-notes"`, the `DisclosureState` hook) whose summary
  reads „⚠ 1 Achtung · ✳ 1 Hinweis — Details anzeigen“: each count with
  its glyph (aria-hidden) and its word in the severity word's type (11 px,
  650, uppercase, 0.04 em), then the toggle in muted underlined ink. The
  line takes the highest folded severity's tokens (`--attention`: the
  warning border and soft fill; `--note`: the muted ones). Opened, the
  toggle reads „— Details ausblenden“ (the stylesheet swaps it on `[open]`,
  Sprint 22 closing act) and the notes stack in `.data-note-group__body` with the `--space-2` gap. One item does
  not fold. The page passes only the notes that may fold: a problem never
  folds, and a note that names rows left out of a total never folds.
- **⑤ Problems lead** their block: a problem note never folds and comes
  first, then the notes that name excluded rows, then the fold. A problem
  clamps like every note.

### Wealth → Bestände, as built

- **Datenqualität** (`#portfolio-data-quality`, one status region
  `[data-role=dq-notes]`, the `--space-2` gap): the problem notes first
  (negative holdings, two scales forward and reverse, quotes that do not
  match their bookings, in that order), then the notes that name rows left
  out of the totals (no price, no exchange rate, cash accounts not
  counted), then one fold (`#dq-folded-notes`) of the notes that only
  qualify the totals (trade-priced: note; stale quote and pre-1970 dates:
  attention). Every note clamps (`id="<data-role>-note"`). The two sync
  buttons sit in their notes' actions, visible under the clamp. On the
  review seed at 1280 px the fold reads „1 Achtung · 1 Hinweis — Details
  anzeigen“; at 390 px every note shows three lines and „mehr“ where cut.
- **Beitrag je Position** (`#performance-contribution`): „Beitrag je
  Position“ and the section's ⓘ sit in `.section-title` inside
  `.contribution__head`, the scope span after them as before. The ⓘ holds
  three lines: „Beitrag = Endwert − Anfangswert − Zu-/Abflüsse + Erträge −
  Kosten“, „Anfangswert: der Schluss des Vortags“, „Positionen und
  Restposten ergeben genau das Ergebnis im Zeitraum; Einzahlungen und
  Entnahmen sind kein Ergebnis“. The basis line under the table keeps „je
  Position in EUR, einschließlich der Währungsbewegung“. The one msgid of
  the line is cut into one msgid per clause; no translation changed. The
  unvalued note (`#contribution-unvalued-note`) names rows the sum counted
  at zero: it clamps and never folds. Measured at 390 px: the panel spans
  x = 16 to 374.

### Übersicht, as built

- **The value card's note** (`#wealth-card-excluded`): it names what the
  total leaves out, so it clamps and never folds; „Nicht in der Summe: …“
  leads its text, and „Details in Vermögen →“ sits in its actions, visible
  under the clamp. The view sentence stays in the text.
- **Abgeschlossene Trades**: „Abgeschlossene Trades“ and the section's ⓘ
  sit in `.section-title` inside `.section-head`, „Alle Trades →“ at its
  end as before. The ⓘ holds „p. a. erst ab 365 Tagen Haltedauer und nur,
  wo ein Zinssatz die Zahlungen löst“; the basis line keeps „Die 5 zuletzt
  abgeschlossenen · Ergebnis in EUR · FIFO über alle Depots, unabhängig
  von der Ansicht“. The exclusion note (`#trades-card-excluded`) and the
  load error clamp.
- **Fällig**: „Fällig“ and its ⓘ in `.section-title`. The ⓘ holds „Ein als
  Zeitraum oder Monat angegebener Termin gilt als fällig, sobald irgendein
  Tag, auf den er fallen kann, im Horizont liegt.“; the basis line keeps
  the set and the window.
- **Ziel-Abweichungen** and the **KPI strip** do not change: their lines
  are basis clauses, and the strip's already ends in its own ⓘ.
- **Datenqualität**: the line (`#dashboard-dq-line`) clamps at its
  severity and stays visible.

Each split line's msgid is cut into one per clause; no translation changed.
Measured on the review seed at 390 px: both section panels span x = 16 to
374, and every note shows three lines with „mehr“.

### Cashflow, as built

- **Trades**: the facet's ⓘ keeps its text and, after a blank line, takes
  „Einlieferungen eröffnen keinen Lot“ and „p. a. erst ab 365 Tagen
  Haltedauer und nur, wo ein Zinssatz die Zahlungen löst“, one per line.
  The list's basis line keeps „Gebühren und Steuern in Einstand und Erlös ·
  Erträge während der Haltedauer nicht enthalten“. Both exclusion notes
  (`#realized-excluded`, `#realized-unmatched`) clamp and never fold; the
  backfill's reason („Die tägliche Synchronisation der Wechselkurse kann
  einen vergangenen Tag nicht nachtragen. …“,
  `[data-role=fx-backfill-reason]`) reads in the note's text and clamps
  with it, „Historische Wechselkurse nachladen“ and its status sit in the
  actions; „Die 2 Verkäufe“ sits in the unmatched note's actions.
- **Erträge, Flüsse, Kosten**: each exclusion note (`#income-excluded`,
  `#flows-excluded`, `#costs-excluded`) clamps the same way, the backfill
  button in view. Their facet ⓘ and basis lines do not change.
- The facet ⓘ panels open below and stay inside the screen (⑦): at 390 px
  on the review seed they span x = 86 to 374.

### Sprint 23's pages, as built *(board `mockups/ux-design-2026-11-03-sprint23-i1`)*

- **Vermögen → Allokation** is conformant: nothing moves into an ⓘ. The
  findings (`.allocation-findings`) lead with the target conflict
  (problem), then the overshoot and the stale target; each clamps, and its
  remedy link leaves the sentence for the note's actions as a command of
  its own („Plan auf der Klassifizierungsseite kürzen“, „Positionsziele und
  Kategoriegewicht auf der Klassifizierungsseite angleichen“, „Auf der
  Klassifizierungsseite neu hinterlegen“). „Daten als Tabelle“
  (`#allocation-disclosure`) carries the `DisclosureState` hook (#1339).
- **Cashflow → Trades** (Sprint 22 R5 re-read against board
  `ux-design-2026-11-02-sprint23` 02 ①d): with two or more reasons in
  `#realized-excluded` the lead keeps every count, once, and each reason
  then names its sales without a count, „‹Grund›: ‹Namen›.“ („Ohne
  gespeicherten Wechselkurs“, „Kauf ohne Gegenwert in der Währung des
  Verkaufs“, „Dritte Währung“, „Kauf in anderer Währung bezahlt“, „Kauf mit
  Betrag null“; `ExcludedSales.named/2`). One reason alone keeps its
  sentence, which leads with its count. What the four reasons other than
  a missing rate mean sits in the facet's ⓘ after a blank line, one per
  line (`ExcludedSales.definitions/0`); the missing rate is defined by the
  facet's text already (⑥). The backfill's sentence and „Historische
  Wechselkurse nachladen“ render only while a reason the backfill fixes is
  present (no stored rate, a buy without a figure in the sale's currency);
  R5's reasons alone offer no remedy (UX-DR25 clause 3). The Overview
  card's note keeps its sentences. The facet's money reads with a text
  space before the currency („501,00 EUR“, #1321).
- **Snapshots** is conformant, with the board's reading 3: „Vergleich gegen
  „…““ and a new section ⓘ sit in `.section-title`; the ⓘ holds the cost
  definition („Transaktionskosten = …“, cut from the basis line) and „Der
  Vergleich ist brutto und nur Kursentwicklung — Dividenden sind noch
  nicht enthalten.“, whose note is gone: it stated no data fact. The basis
  line keeps „seit … · in EUR · brutto, nur Kursentwicklung“, one msgid per
  clause. The gaps note (`#comparison-gaps-note`) leads with its count
  („Nicht enthalten: 20 Positionen ohne verwendbaren Kurs oder Wechselkurs
  zum Stichtag — …“), clamps and never folds. The transaction costs read
  „4,90 EUR“ (#1321).

### Wertpapier, as built *(Sprint 23 Lane I; board `mockups/ux-design-2026-11-03-sprint23-i1`)*

Conformant, with the board's reading 1: a tab with no heading (Chart,
Kurse, Research, Termine) ends its kept basis line in the section ⓘ, and
the line is a `div` with its class and role, since a `<details>` is not
phrasing content.

- **Trades**: „Abgeschlossene Trades (FIFO)“ sits in `div.section-title`
  with the section ⓘ, which holds Cash flow's two rules („Einlieferungen
  eröffnen keinen Lot“, the p. a. rule); `[data-role=trades-basis]` keeps
  „Über alle Depots · Gebühren und Steuern im G/V, nicht in Ø Kauf und
  Ø Verkauf · Erträge während der Haltedauer nicht enthalten“, one msgid per
  clause. Both notes clamp; the unmatched sells' list sits in the actions.
- **Kurse**: the line says „Kursbasis: wie erfasst.“ once. Its ⓘ holds both
  layouts' sentences (the table's Gespeichert column, the phone row's line
  under the close), so the per-layout swap of G6 (`.quotes-basis__table`,
  `.quotes-basis__rows`) is retired. The manual-quote note clamps,
  „Freigeben…“ in its actions.
- **Chart, Research, Termine**: each line keeps its first sentence (series
  and currency; the set) and its ⓘ holds the rest, one sentence per line.
- **Überblick**: the problem notes (implausible quote, both two-scales
  notes) lead and clamp, their links in the actions. Every other note on
  the page (Bestände's unvalued rows, the retracted thesis) clamps.

**Steuern** is conformant: nothing moves; the budget's notes
(`budget-stale`, `budget-incomplete`) and each statement's findings clamp,
their buttons in the actions.

**Ansichten** is conformant under the board's reading 2 (⑥): the views' and
the buckets' basis lines restated their headings' ⓘ and left without a
copy; the assignment line (the pointer to Konten & Depots and the accounts
without a default bucket) stays whole.

### Sprint 23's later pages, as built

Board `mockups/ux-design-2026-11-03-sprint23-i1` classifies each text;
a page listed here conforms to the anatomy above without a deviation.

- **Risiko**: conformant. „Eigene Regeln“, „Kennzahlen des Portfolios“
  and „Anlageklassen-Obergrenzen“ each gain a section ⓘ with the method
  sentences of their basis line or empty state; the as-of and view, the
  series, currency and √365, and „Keine Obergrenze konfiguriert …“ stay.
- **Klassifizierungen**: conformant. The assignment nudge
  (`#assignment-nudge`) and the category result's exclusion note
  (`#category-result-excluded-note`) name rows left out, so they clamp and
  never fold; „Nicht zugeordnet“ and the disclosure „Die N Positionen“ sit
  in their actions. The basis line keeps its own ⓘ. A category whose held
  members are not all priced reads the sum of the priced ones, with
  „ohne N Position(en)“ beneath it (`.cat-value .cell-note`, the member
  rows' cell-note voice, block below the figure); only a category with no
  priced member keeps „—“ (⑨, #1362's S2 line).
- **Import (Vorschau)**: conformant. „Alle N Einträge sind bereits
  importiert …“ (`#nothing-to-import-note`) clamps; its pointer to the
  correction section is part of its sentence and stays in the text. The
  configured-securities note clamps with its title and remedy sentence in
  the text and the security links in its actions. The parser warnings
  clamp with their heading and rows in the text (under the clamp the rows
  are no scroller of their own, so the clamp counts their lines; expanded,
  they scroll again) and the copy button in the actions. „N Wertpapiere
  passen zu bestehenden Einträgen“ (`#import-matched-securities`) keeps
  its open state across patches (`DisclosureState`, #1339).

## Amendment 2026-11-02 — The booking drawer states a trade's cash *(Sprint 23 R2, board `mockups/ux-design-2026-11-02-sprint23/02-money` ①a, pick Q4 = (b); issue 1371; ADR-0053's amendment of 2026-11-02)*

Amends Components → Booking drawer and the 2026-11-01 amendment above
("The booking drawer opens a row in the currency it is stored in").

**A buy or sell that stores its cash (`gross_amount`) and no settlement
amount** — an imported row, a legless cross-currency row, a trade the API
booked with its cash — shows that cash in the edit drawer. Top to bottom:

1. Type, date, depot and security, unchanged.
2. Quantity and price, unchanged (a legless row's price label names its
   stored currency, as above).
3. **The cash field**, the last field of that grid: „Betrag (EUR)“, the
   drawer's existing `Amount (%{currency})` label in the currency the cash
   is stored in, an `input.num` named `transaction[gross_amount]`, so it is
   part of the submitted form and a save always states it. It opens with
   the stored digits („806“). Its help line (`#stored-cash-help`,
   `data-role="stored-cash-help"`, `p.form-help`) reads „Das Geld, das das
   Konto bewegt. Gespeichert: 806,00 (wie importiert).“; a row no import
   stored drops the parenthesis, and so does an imported row whose journal
   records a change of its cash (amended 2026-11-02, the sprint PR's
   closing act). The input's `aria-describedby` names the
   help line, and its error first when there is one.
4. When quantity, price, fees, taxes or the type (Kauf/Verkauf) differ
   from the stored ones, one
   **attention** data note below the grid (`data-role="cash-restate"`,
   `AppShell.data_note` with `:attention`): „Menge, Preis, Gebühren, Steuern
   oder Kauf/Verkauf geändert: Der Betrag folgt nicht von selbst. Vorgeschlagen sind
   816,00 = 10 × 81,00 + 5,00 + 1,00. Speichern übernimmt, was im Feld steht
   — den abgerechneten Betrag eintragen, wenn er abweicht.“ A sale's sum
   reads with minus signs („358,50 = 4 × 91,00 − 3,00 − 2,50“): its cash is
   net of fees and taxes. The quantity reads in its own scale, the money
   figures with at least two places, all in the page's notation.
5. The derived-currency line, the legless note, „Kosten und Notiz“ and
   the foot, unchanged.

**Behaviour.** A change of quantity, price, fees or taxes, or of the type
between Kauf and Verkauf (the sum's sign flips), prefills the field with
what the figures derive, rounded to the cent; a figure the
operator types into the field stands until a figure changes again. Figures
and type changed back to the stored ones put the stored cash back in the
field, and the note goes (amended 2026-11-02, the sprint PR's closing act,
with the note on a type change). Saving
takes what the field states. A figure off by more than a cent is refused by
the ledger with the field's own error (`#tx-error-gross_amount`): „passt
nicht zu Menge × Preis, Gebühren und Steuern — erwartet 816,00“, the
expected figure in the page's notation; a blank field is refused as
missing. A note or date edit sends the stored cash unchanged and needs no
check. The rule is the server's (ADR-0053's amendment): the API's PATCH
answers the same refusals. A row with settlement legs keeps the settlement
fieldset and shows no cash field, and so does a form that now describes a
cross-currency settlement: its fieldset derives the cash.

## Amendment 2026-11-02 — The merge previews list the external flows a collapse removes *(Sprint 23 V2, board `mockups/ux-design-2026-11-02-sprint23/01-coverage` ①b, a conformance repair, before/after; pick Q3 = keep; issue 957, ADR-0050 §16 invariant 9)*

Amends "Lifecycle merge — preview and confirm" (the depot variant) and
"Security merge — target, identity, preview" above. The API serves each
outcome's `flow_changes` with `flow_basis` (Sprint 22 A4); the screens
showed only the absorbed flows, as a phrase in „Ändert auch“. Built in
`PortfolixirWeb.PortfolioAccounts.MergePreview.flow_changes/1`, which the
security preview calls unchanged. It reads the "remove as duplicates"
outcome's `flow_changes` of the same preview the API serialises, in the
API's order; nothing is computed twice.

- **Placement.** The depot preview: after the equal bookings' choice,
  before the notes. The security preview: with entries, after the choice
  form; without, its one line right after the FIFO line
  (`[data-role=merge-fifo]`), the anatomy that line already uses. The
  section is shown whatever the choice: its heading says which answer it
  describes.
- **The section** (`section.merge-flows`, `data-role="merge-flows"`, a grid
  with a 4 px gap): `div.section-title` holds `h3.merge-block-head`
  „Externe Zu- und Abflüsse“ with its qualifier as `small` („bei „als
  Duplikate entfernen““, muted, 500) and the section's ⓘ
  (`AppShell.section_info`, I1 ①). Then the table, its two-line rows, and
  the basis line.
- **The table** (`.data-table-wrapper.merge-wide >
  table.data-table.merge-flows-table`): Datum · Wirkung · Buchung · wo ·
  Stück · Fluss, the last two `.num`. One row per entry
  (`tr[data-role=merge-flow]`, with `data-kind`, the ISO `data-date` and
  the collapsed booking's `data-transaction-id`):
  - **Datum** through `Format.date`.
  - **Wirkung** names the kind: `removed` „entfällt“, `boundary_removed`
    „entfällt an der Ansichtsgrenze“, `absorbed` „vom gesetzten Saldo
    aufgenommen“.
  - **Buchung · wo**: the collapsed booking's kind and security („Kauf ·
    Cobalt Ridge Logistics SE“), and as its `small.cell-note` where the
    flow sits: the depot for `removed`, „Ansicht „Nur Neuzugang““ for
    `boundary_removed`, the cash account for `absorbed`.
  - **Stück**: the units the day's flow no longer carries, exact and signed
    as served („-5“), „—“ where the entry has none.
  - **Fluss**: the amount in its currency („-96,00 EUR“), „—“ where the
    walk values the units at the day's price, and as its `small.cell-note`
    what it is valued at: „zum gebuchten Preis“ (`booked_price`), „zum
    gebuchten Wert“ (`booked_value`, and an absorbed cash leg, whose
    `valued_at` the API leaves null), „zum Tageskurs“ (`market`).
  The table fits the sheet instead of scrolling (`min-width: 0; width:
  100%`): its text cells and both cell notes wrap, the two `.num` cells'
  figures keep their line.
- **Under 720 px** the table gives way to the preview's two-line rows
  (`ul.merge-lines.merge-narrow`, `li[data-role=merge-flow-line]` with the
  same data attributes): „14.03.2025 · entfällt“ as the muted head, the
  amount right-aligned below it, and one small line „Einlieferung · Helios
  Solar Systems SE · Depot 1 · -5 Stück · zum gebuchten Preis“ (the units
  only where the entry has them). Exactly one of the two forms shows.
- **The ⓘ** holds the five method sentences of `flow_basis`, one per line:
  what „entfällt“, „Ansichtsgrenze“ and „Gesetzter Saldo“ mean, why the
  preview lists flows and not a recomputed return, and that view
  membership is read as it stands. **The basis line** (`p.merge-basis`)
  stays visible under the table: „Je Eintrag ein Fluss der
  zeitgewichteten Rendite, der beim Entfernen der Duplikate entfällt oder
  wandert · Beträge in der Währung des Kontos“.
- **Empty state:** with no entry — with or without equal bookings — one
  `p.merge-basis[data-role=merge-flows-none]`: „Externe Zu- und Abflüsse:
  Keiner entfällt oder wandert; die Rendite liest dieselben Flüsse.“ No
  heading, no ⓘ.
- **Q3 = keep:** „Ändert auch“ in the „als Duplikate entfernen“ option keeps
  its absorbed phrase („ein gesetzter Saldo von … am … nimmt … auf“): it is
  what the operator reads while choosing; the section lists the same entry
  among the others.
- **Parity.** The LiveView tests compare every row with the API's entry
  for the same pair: count, kind, date, collapsed booking, quantity and
  amount (`test/support/merge_flows_case.ex`).

## Amendment 2026-11-02 — The audit journal *(Sprint 23 V3, idea U2; board `mockups/ux-design-2026-11-02-sprint23/03-journal`, picks Q5 = A and Q6; plan D-5, D-8; ADR-0022's amendment of 2026-11-02)*

The operator's view of `GET /api/v1/journal` (`portfolixir.journal.list`),
the read the agent has had since Sprint 19. Built in
`PortfolixirWeb.JournalLive`, `PortfolixirWeb.Journal.Row` (the words and
the links) and `PortfolixirWeb.Journal.Change` (the change and the fold).
The page and the API read the journal through one module,
`PortfolixirWeb.Api.V1.JournalQuery`: the same parameters, the same rows,
the same page, so what the operator sees is what the agent read.

### Placement

The last entry of the sidebar's „Verwaltung“ group, after
„Klassifizierungen“: `#nav-journal`, „Audit-Journal“, the clock icon,
current on `/journal` (Q6). The top bar reads „Audit-Journal“ over „Jede
gespeicherte Änderung, wer sie machte und was vorher stand“.

### Anatomy, top to bottom

1. **The section** `#journal-panel`, an h2 „Einträge“. No ⓘ: the page
   carries no method sentence; its basis line says what the list is.
2. **The chips** (`#journal-chips`, `.filter-chips`, `role="group"`, named
   „Journal filtern“), two families: „Akteur“ — Alle · Operator · Agent ·
   Import · System (`owner_ui`, `api_token_rw`, `import_session`,
   `system_job`; a read-only token writes nothing and has no chip) — and
   „Vorgang“ — Angelegt · Geändert · Gelöscht · Angelegt oder ersetzt. One
   actor chip is pressed („Alle“ without a filter); an operation chip
   pressed again clears its filter. Chips are buttons with `aria-pressed`.
3. **The kind and the scenarios** (`form#journal-filters.journal-filters`,
   a wrapping flex row under the chips): the select „Alle Arten“ plus every
   `resource_type` code a journaled writer files under, each in words
   (`Row.kind_label/1`: „Transaktion“, „Wertpapier“, „Verrechnungskonto“,
   „Regel“, „Erfasste Abrechnung“, „Zusammenführung“ …; a code no label
   knows yet reads as itself, and a kind the URL names that the list does
   not carry is offered too), and the checkbox „Was-wäre-wenn-Szenarien
   einbeziehen“ (13 px, inline-flex, 6 px gap).
4. **The basis line** (`.summary-basis`, `data-role="journal-basis"`), one
   clause per fact, joined by „ · “: „Neueste zuerst · 7 Einträge · Akteur
   Agent · Vorgang Gelöscht · Art Wertpapier · ohne
   Was-wäre-wenn-Szenarien · Zeiten in UTC“. A filter not set has no
   clause. One entry reads „nur Wertpapier 12“ in place of the kind. A cut
   answer reads „die neuesten 100 Einträge“ (UX-DR26).
5. **One entry's history**: with `resource_id` set, a `.hint` under the
   basis line holds „Alle Einträge zeigen“, back to `/journal`.
6. **The table** (`.data-table.journal-table` in `.journal-table-wrap`, a
   reading table at `min-width: 0`, cells wrap, top-aligned; the time, the
   actor and the operation never wrap). Columns: Zeit (UTC) · Akteur ·
   Vorgang · Eintrag · Änderung. Each row `#journal-entry-<id>`:
   - **Zeit (UTC):** the date in the page's notation and the time to the
     second, UTC, tabular figures („02.11.2026 18:00:23“).
   - **Akteur:** the actor in words, the token's name (`actor_label`) as
     the cell's `.cell-note` second line („review seed“). Since ADR-0054
     tokens carry names people chose, so FU-6's reason to hide the label
     no longer holds.
   - **Vorgang:** Angelegt · Geändert · Gelöscht · Angelegt oder ersetzt.
   - **Eintrag:** the kind, the id and the stored name („Regel 9 ·
     Barreserve höchstens 30 %“); a booking, which has no name, its kind and
     date („Transaktion 67 · Einlage 05.05.2025“). The text is a link to the
     page the entry is read on where one exists — a security (and its
     quotes, events, notes, former ISINs, category assignments) its own
     page, an account, a depot and their buckets Accounts & depots, a merge
     its record (`/portfolios?merge=<id>#merge-records`), a rule Risk, a tax
     record Tax, a snapshot its comparison, a classification or a category
     its tree, a target the allocation tab, a bucket or a view the views
     page — and plain text for a delete, a portfolio, a setting and a
     retired import row. A booking has no page of its own (found while
     drawing 6) and links the history. Under it the `.cell-note` „Nur
     dieser Eintrag“, a patch to `/journal?resource_type=…&resource_id=…`.
   - **Änderung:** what the operation did (step 7), then the fold (step 8).
7. **The change lines** (`.journal-change__line`, block, wrapping
   anywhere): an update — and an upsert that replaced a row — has one line
   per field whose stored before and after differ, „name: ~~Festgeld~~ →
   Festgeld Plus“: the stored key as the API names it, the old value
   `.journal-change__from` (muted, struck, 1 px), the arrow
   `.journal-change__arrow` (muted, `aria-hidden`; a screen reader hears
   „geändert in“), the new value. `inserted_at` and `updated_at` move on
   every update and stay out of the lines. A value is cut at 80 characters
   with „…“; a list or a map reads as JSON, none as „—“. A create has no
   line. **A delete reads „gelöscht, mit allen Werten“** — the page reads
   the operation, not the diff, because a row delete's stored `after`
   repeats the deleted row (found while drawing 7).
8. **The fold** (`details.journal-values`, closed, its summary the quiet
   `.disclosure-summary` with the chevron: „Gespeicherte Werte“): a 12-px
   table Feld · Vorher · Danach (headers 600, muted). An update lists the
   changed fields, timestamps included; a create every stored value, its
   „Vorher“ „—“; a delete every value of its before-image, its „Danach“
   „—“. A value is cut at 300 characters; the API carries the whole image.
   Every stored value is set in `<bdi>` (G12.2-B).
9. **The next page** (`p.journal-more`): when the API's answer is cut,
   „Ältere Einträge zeigen“ (`data-role="journal-more"`) patches the limit
   one page (100) larger, up to the API's maximum of 1000. At the maximum
   a `.hint` (`data-role="journal-at-max"`) reads „Hier stehen die neuesten
   1000, mehr fasst eine Seite nicht; ein Filter erreicht ältere
   Einträge.“ A whole answer shows neither.
10. **Empty:** `#journal-empty`, one `.empty-state` sentence, „Kein Eintrag
    passt zu diesen Filtern.“, with „Alle Einträge zeigen“; no table. (A
    fresh instance is never empty: the built-in tax parameters are
    journaled at migration.)

### The URL is the view

Every control writes its parameter into the URL with `push_patch`, in one
fixed order — `resource_type`, `resource_id`, `actor_type`, `operation`,
`since` (added 2026-11-05, Sprint 24 J3; see the amendment below),
`include_scenarios`, `limit` (only when not 100) — the API's names and
values, so a link reproduces the view and an agent's link opens the rows
it read (the history's `?since=` rule, #731). A filter change starts again
from the newest page; another kind drops the one entry. A parameter the
API would refuse with a `422` reads as absent (LiveParam, #868).

### Under 560 px *(UX-DR27)*

The table hides; `ul.phone-rows.journal-rows` shows one `.phone-row` per
entry, one column (an entry has no figure): the name line (14 px, 600)
„02.11.2026 18:00:23 · Geändert · Agent (review seed)“; the identifier
line (12 px, muted) with the entry's link and „Nur dieser Eintrag“; then
the change lines (13 px) and the fold, full width. The chips wrap, two
rows per family at 390 px, and the select and the checkbox stack. Nothing
scrolls sideways. *Beyond the board's phone frame, stated:* the frame drew
neither the fold nor „Nur dieser Eintrag“; the build keeps both, so a phone
reads what a desktop reads.

### The `app.css` rules of the pick

One block after `.merge-date-link`: ① `.journal-filters` and
`.journal-filters__scenarios`; ② `.journal-table` at `min-width: 0`, wrapping,
top-aligned cells, nowrap time, actor and operation, `td.journal-change` at
least 16 rem; ③ `.journal-change__line`, `__from`, `__arrow`; ④
`.journal-values` and its table; ⑤ `.journal-rows .phone-row` one column and
`.journal-table-wrap` hidden under 560 px; ⑥ `.journal-more`. Every colour is
a token (`--color-text-muted`), so light and dark and the three accents
follow without a rule of their own.

### Stated, not settled here

- **Field names are the stored keys** („name“, „cash_account_id“), not
  words as the board drew them („Name“, „Verrechnungskonto: Festgeld →
  Festgeld Plus“): the keys are what the agent reads, and words — or an id
  resolved to a name — for every field of thirty kinds is its own story.
- **A create says no summary line** where the board wrote one by hand
  („Steuerjahr 2025 · Stand 31.12.2025 · …“); its fold holds every value.
- **An entity deleted after an entry** still links from its older
  entries, to the page that once showed it: the page checks no row's
  existence, which would cost a read per entry.
- ~~**No time filter**: „this week?“ is read by paging (found while drawing
  5, idea I16).~~ (2026-11-05, Sprint 24 J3: the journal could not be paged
  past 1000, so I16 became the date field „Seit“; see the amendment below.)

## Amendment 2026-11-05 — The audit journal since a date *(Sprint 24 J3, idea I16; board `mockups/ux-design-2026-11-04-sprint24/01-journal-since`, pick Q1 = A; plan D-4)*

`GET /api/v1/journal` and `portfolixir.journal.list` take `since` (J2): a
date, an instant, or the cursor a full page answered as `as_of`, read by
the paged delta reads' parser, the entries after the cut oldest first. The
page takes the same parameter, read through `JournalQuery` as every other
one, and shows the same rows **newest first**: a screen answers „what
changed this week“, a poller walks forward. Built in
`PortfolixirWeb.JournalLive`.

### Anatomy

1. **The field** (① on the board): in `form#journal-filters`, right after
   the kind's `label.journal-filters__kind` and before the scenarios,
   `label.journal-filters__since` — the text „Seit“ (English „Since“), then
   `input#journal-since`, named `since`, the app's ISO date input
   (UX-DR19, the 2026-08-10 resolution above: `type="text"`, placeholder
   `YYYY-MM-DD`, the pattern, maxlength 10, no `inputmode`), sent on blur
   (`phx-debounce="blur"`) so a half-typed date never patches the cut away.
   The board drew a native date input; the build follows UX-DR19, which
   gives the native picker up app-wide. Empty means no cut. The label has
   the scenarios checkbox's anatomy: inline-flex, centred, a 6 px gap,
   13 px; the input inherits the page's font, `calc(12ch + 20px)` wide. It wraps with the form's other controls, so
   at 390 px it stacks under the kind like the checkbox; nothing scrolls
   sideways.
2. **What it sends:** the form's one `phx-change` carries it with the kind
   and the checkbox; Enter submits the form to the same handler
   (`phx-submit`, closing act, J3), so the chips' actor, operation and one
   entry stay, where a native submit would GET `/journal` from the form's
   own fields alone. A typed date, on blur, patches `/journal?since=<YYYY-MM-DD>`,
   the start of that day in UTC, and the list starts again from its newest
   page; an emptied field patches the cut away. A value it cannot read
   („2026-10-2“, „2026-10“) keeps the cut as it is and patches nothing
   (closing act, J3), so a mistyped digit never widens the list to the
   whole journal, and the field keeps the typed text with the browser's
   `:invalid` mark from its pattern.
3. **A cut handed over** shows as itself: a date fills the field with it.
   An instant or a cursor (`2026-10-28T09:15:02Z`,
   `…T09:15:02.250000Z~48`) fills it with its UTC date, and is kept as
   handed over while the field still shows that date, so a change of
   another filter does not widen it to the start of the day; a date the
   operator picks replaces it. An unreadable `since` reads as absent, as
   every parameter the API would refuse (LiveParam, #868), and says so
   (closing act, J3): under the basis line an attention data note
   (`data-role="journal-since-unread"`) reads „„Seit“-Wert „garbage“ ist
   nicht lesbar — das ganze Journal wird gezeigt.“ (English "The “Since”
   value “garbage” is not readable — the whole journal is shown."), for
   `garbage`, a cursor cut after its `~` or `2026-13-01` alike, so the
   whole journal is never taken for the slice the link meant. The value is
   the URL's, untrusted: escaped text in a `<bdi>`, cut to 40 characters
   and „…“.
4. **The basis line** (② on the board) names the cut in its existing clause
   order, right after „Neueste zuerst“: „Neueste zuerst · seit 28.10.2026
   (UTC) · die neuesten 100 Einträge · ohne Was-wäre-wenn-Szenarien · Zeiten
   in UTC“ (msgid „since %{date} (UTC)“). A date reads in the page's date
   notation; an instant or a cursor as its UTC time to the second, the
   rows' notation („seit 28.10.2026 09:15:02 (UTC)“). No cut, no clause.
5. **The next page:** „Ältere Einträge zeigen“ keeps `since` in its link and
   grows the limit within the cut; at the maximum the hint stands as
   before, and a later „Seit“ or a filter reaches older entries.

### The `app.css` rule

One block after `.journal-filters__scenarios`: `.journal-filters__since`
(inline-flex, `align-items: center`, 6 px gap, 13 px) and its input
(`font: inherit`, `width: calc(12ch + 20px)`). No colour of its own. The
width is twelve characters plus the input's 9 px paddings and 1 px borders,
which the border-box takes from it (closing act, J3): `11ch` left about
eight characters of text and cut „2026-10-20“, and `calc(10ch + 20px)` or
`calc(11ch + 20px)` still cut the placeholder „YYYY-MM-DD“, whose letters
are wider than digits. Measured in Chromium at 13 px, the placeholder
fits whole in Inter, DejaVu Sans, FreeSans and Arial.

### Stated, not settled here

- **The board drew a date only.** An instant or a cursor in the URL (an
  agent's next `since`) is the build's addition: the field cannot hold a
  time, so it shows the date and keeps the instant (item 3), and the basis line
  names the time to the second (item 4), so the cut on screen is the cut the
  agent read.
- **The phone frame** places the field where the desktop does, after the
  kind; the form's flex row wraps it, as it wraps the checkbox.

## Amendment 2026-11-04 — Wealth → Performance: the costs line under the benchmark rows *(Sprint 24 B2, idea I17; board `mockups/ux-design-2026-11-04-sprint24/02-benchmark-costs`, pick Q2 = A; ADR-0046's amendment of 2026-11-04)*

The Performance block's benchmark comparison (`#kpi-benchmark`, ADR-0046
§4) says what the real portfolio paid beside the frictionless benchmark.
Built in `PortfolixirWeb.PortfolioLive`; the figures are the comparison's
own `costs_paid`, the payload `GET /api/v1/performance/benchmark` (and
`/views/:id/…` under a view) serves, so the screen and the agent state the
same two figures (Sprint 24 D-1, criterion 4).

### Anatomy

1. **One line, once, under the rows:** `p.benchmark-costs`
   (`data-role="benchmark-costs"`), a direct child of the card after
   `ul.benchmark-rows`, never inside a row: the costs are the scope's, the
   same for every benchmark of one request. It reads „Im Zeitraum gezahlt:
   Gebühren 84,20 EUR · Steuern 312,55 EUR — die Benchmark zahlt keine.“
   (English "Paid in the period: fees 84.20 EUR · taxes 312.55 EUR; the
   benchmark pays none."), each figure `Format.money` and the base
   currency in its own `span.benchmark-costs__fig`. A window with no cost
   reads „Gebühren 0,00 EUR · Steuern 0,00 EUR“; the line is not dropped,
   because zero is a booked answer.
2. **The ⓘ's sentence**, after the comparison's own definition in
   `#tip-benchmark`, on its own line (`span.benchmark-costs__info`), in the
   page's scope (closing act, B2): under the total „Gezahlt im Zeitraum:
   die Gebühren und Steuern, die im selben Zeitraum über alle Portfolios
   gebucht wurden, umgerechnet zum Kurs ihres Buchungstags; Erstattungen
   mindern die Steuern. Nicht enthalten ist der Ertrag, den das gezahlte
   Geld sonst erwirtschaftet hätte.“ (English "Paid in the period: the
   fees and taxes booked in the same period across all portfolios,
   converted at their booking day's rate; refunds reduce the taxes. Not
   included is the return the money paid would otherwise have earned.");
   under a view „… die im selben Zeitraum von den Verrechnungskonten
   dieser Ansicht gezahlt wurden, …“ ("… paid in the same period from the
   cash accounts in this view, …"), because a view counts a cost where the
   cash account that paid it counts (the amendment's point 3). The board's
   „dieses Portfolio (diese Ansicht)“ said "this portfolio" on the total,
   which spans every portfolio.

### Its states

- **Computing:** the line is absent while the card waits on its skeleton
  (`data-waits="performance"`); it appears with the rows, from the same
  comparison.
- **Superseded** (ADR-0032 §6, the previous walk served while the fresh
  one computes): the line stands with the rows.
- **Failed:** the card shows „—“ and no line. A benchmark that covers no
  day still has its row („Sparplan: —“), so the line stays.
- **A cost not converted** (closing act, B2; the amendment's point 2: such
  a cost is "excluded from the totals and named"): a cost with no stored
  rate on its booking day is in neither sum, and the line names it after
  its sentence, in `span.benchmark-costs__excluded`
  (`data-role="benchmark-costs-excluded"`), by the count and currencies of
  the payload's `costs_paid.excluded`: „1 Kostenposten in USD ohne
  gespeicherten Kurs am Buchungstag ist nicht enthalten.“ (English "1 cost
  in USD has no stored rate on its booking day and is not included.";
  plural „2 Kostenposten in CHF, USD … sind nicht enthalten.“). With none
  excluded the clause is absent.

### What it never says

No figure is subtracted from „Sparplan: …“ and no rest is named; nothing
on the card is labelled „Auswahl und Timing“ / "selection and timing"
(the amendment's point 4: a fee paid early would have compounded until the
window's end, which the booked figure leaves out). A LiveView test pins
the absence in both languages.

### The `app.css` rules of the pick

After `.benchmark-row__coverage`: `.benchmark-costs` (block, `--space-1`
above, 12.5 px, `--color-text-muted`, the rows' detail ink);
`.benchmark-costs__fig` (600, `--color-text`, tabular figures,
`white-space: nowrap`, so a figure never breaks between its amount and its
currency); `.metric-tooltip p .benchmark-costs__info` (block, 6 px above).
The space between a label and its figure („Steuern 4,50 EUR“) is a
no-break space, set by `costs_paid_line/1` before each slot in every
language, so at 390 px a label never ends a line with its figure on the
next (closing act, B2). Every
colour is a token, so light and dark and the three accents follow.

### Stated, not settled here

- **The ⓘ speaks in the page's scope** (closing act, B2): the board's
  parenthesis „dieses Portfolio (diese Ansicht)“ stood on the total too,
  where it named one portfolio for a sum over all of them; the sentence
  now has a total and a view variant (anatomy point 2).
- **Excluded costs are named on the line** (closing act, B2): the board
  drew no mention, and the first build named them only in the payload's
  `costs_paid.excluded`, so a missing rate read as a smaller cost on the
  screen; the line now carries the clause its states describe.

### The chart's table and its tooltip *(amended 2026-12-12: Sprint 40 V1 and V2, issues 1527 and 1526, R-023 and R-022; board `mockups/ux-design-2026-12-12-sprint40/01-vergleich-diagramm-und-tabelle`, ① A and ② A, adopted by the planning PR's merge; ADR-0046's amendment of 2026-12-12)*

Beside the card, the TTWROR chart with a benchmark wrote a figure under
the benchmark's name that was not its return: the table the drawn
cumulative level, the tooltip a late benchmark's drawn height. Both now
print what the card and `GET /api/v1/performance/benchmark` state, on
„Vermögen“ and in the section „Wertentwicklung“ on a dashboard (one
component, `PerformanceSection.chart/1`):

1. **„Daten als Tabelle“, one column per benchmark**
   (`.perf-data-table`, headed by the benchmark's name). Each row prints
   the benchmark's bought-once return over **that row's** slice, chained
   out of the comparison's `cumulative_return` by the rule of the TTWROR
   column beside it, (1 + c_end) / (1 + c_start) − 1
   (`Performance.slice_return/2`, `Performance.benchmark_slices/2`), so
   both columns measure the same row. Board 01's world, the benchmark the
   only holding at +10 % in each of two months: the December row reads
   +10,0 % in both columns (it read +21,0 %, the level since October).
   The figure is `span[data-role="bench-return"]`, signed, one decimal.
   - A row that ends before the benchmark's first close prints „—“ (it
     printed the portfolio's own figure).
   - The first row a late benchmark reaches counts from its first close
     and names it on its own line under the figure:
     `.perf-cell-since`, a `span` (`data-role="bench-since"`), „ab 28.11.2026“
     (English "from 2026-11-28"). The board drew „ab 28.11.“; the build
     writes the date by `Format.date/1`, as every displayed date. The
     rule `.perf-data-table .perf-cell-since` in `app.css`: `display:
     block`, `--color-text-muted`, 11.5 px, `white-space: nowrap`, so a
     narrow cell never breaks the figure from its sign.
   - Yearly rows, for a period above 366 days, follow the same rule.
2. **The crosshair tooltip** (`ChartCrosshair`,
   {components.chart-tooltip}): after the portfolio's pair, each
   benchmark's name and its bought-once `cumulative_return` on the
   hovered day, never the drawn level: „· Nordlicht Welt ETF +10,0% seit
   28.11.2026“ where it read +15,5 %. „seit 28.11.2026“ (English "since
   2026-11-28") follows a benchmark whose first close is later than the
   period's start (`Performance.benchmark_since/1`), and only that one; a
   benchmark that covers the period names no date. The line stays where
   it was drawn, from the portfolio's level on the benchmark's first
   close: an overlay point carries the drawn level for the line and the
   return for the tooltip.
3. **The ⓘ** of the section and of Wealth's card `#kpi-benchmark` add,
   per late benchmark, one sentence: „Nordlicht Welt ETF wird einmal zu
   seinem ersten Kurs am 28.11.2026 gekauft, später als der Beginn des
   Zeitraums.“ (English "… is bought once on its first close,
   2026-11-28, later than the period's start."). The card's definition
   says the benchmark is held „ab Beginn des Zeitraums oder ab ihrem
   ersten Kurs, wenn der später liegt“.

No payload changes and nothing is stored (the amendment's point 4).

<!-- Sprint 26 V1 begin -->
## Amendment 2026-11-06 — Wertpapier → Prognosen: a security's predictions *(Sprint 26 V1, idea F1; board `mockups/ux-design-2026-11-06-sprint26-f1`, part 1 and part 3; ADR-0055 §5)*

The security page's tenth tab, „Prognosen“ (English "Predictions"), is the
human view of the calls recorded on one security over the API or MCP.
Built in `PortfolixirWeb.Securities.PredictionsTab` (its panel) and
`PortfolixirWeb.PredictionLabel` (the claim, the status, the reason and
the author, shared with Wealth → Prognosen). The entries are
`Predictions.list_with_resolution(security_id: id)`, the read
`GET /api/v1/predictions?security_id=` answers from, so a figure on the
tab is the API's figure, formatted; a LiveView test compares the two.
The tab writes nothing (ADR-0055 §2): no form, no edit, no withdrawal.

### Anatomy

1. **The tab** sits after „Research“ and before „Termine“
   (`#detail-tab-predictions`, `tab=predictions` in the URL): a prediction
   points at a research entry, so the two stand together. The row scrolls
   since #817; ten tabs keep the roving tabindex of #837. The calls are
   read only while the tab is open, since each is resolved from stored
   closes.
2. **The line and its ⓘ** (`div.detail-tab-hint`,
   `data-role="predictions-basis"`), as Research and Termine: „Festgehaltene
   Prognosen zu diesem Wertpapier, die neueste zuerst. Keine wird geändert
   oder gelöscht.“ The ⓘ (`AppShell.section_info`) states the basis in
   seven sentences: permanence; scored at read in EUR at the stored rate
   of each close's day, nothing stored; the start and end close and the
   wait for the end close; the staleness bound; the excess rule with a
   fixed rate compounded daily and 0 % the absolute call; price return
   only; recorded over the API or MCP. The staleness bound is read from
   the computation basis (`Calibration.computation_basis().staleness_days`),
   never written twice.
3. **The list** is the research timeline's anatomy
   (`ol.research-timeline.prediction-timeline`,
   `data-role="prediction-timeline"`), newest first, one
   `li.research-entry.prediction-entry.prediction-entry--{state}` per call
   (`id="prediction-{id}"`, `data-state`):
   - **head:** the status badge (`data-role="prediction-status"`), then
     `span.research-entry__meta` „#21 · 04.11.2026 · Agent · model-alpha-3“
     (the UTC day made; an operator's call reads „Operator“, the model is
     stored text in `<bdi>`);
   - **the claim** (`p.prediction-entry__claim`): one sentence in
     `<strong>` — „Übertrifft {Benchmark} bis {Datum}“, „Bleibt bis {Datum}
     hinter {Benchmark} zurück“, „Steigt / Fällt bis {Datum}“ for
     `rate:0`, „Übertrifft 2,0 % p. a. bis {Datum}“ / „Bleibt bis {Datum}
     unter 2,0 % p. a.“ for a fixed rate, the benchmark's name in `<bdi>` —
     beside `span.prediction-entry__p`, the uppercase label
     „Wahrscheinlichkeit“ and the whole percent („65 %“);
   - **a line under the claim** (`p.prediction-entry__reason`, 12 px,
     muted) only when there is something to wait for or a reason: waiting,
     „Der Auflösungstag ist vorbei; gewertet wird, sobald ein Schlusskurs
     ab dem {Datum} vorliegt, spätestens am {Datum + 7}.“; unresolved, the
     reason as a bold word and a sentence („kein Benchmark-Kurs: Für die
     Benchmark liegt am oder bis 7 Tage vor dem {Start} oder dem {Ende}
     kein Schlusskurs vor.“);
   - **the facts, only once resolved**
     (`dl.research-entry__facts.prediction-entry__facts`): Rendite,
     Benchmark-Rendite, Überrendite (in „Pp“) — the three with **two
     decimals** („+2,45 %“, „+0,18 %“, „+2,27 Pp“), so the rounded parts
     add up within the last digit (closing act, the UAT persona: at one
     decimal „+2,4 % − +0,2 %“ read „+2,3 Pp“); the report's list shows the
     excess the same way — and Schlusskurse (the dates
     of the two closes used, „07.09.2026 → 07.10.2026“). The return keeps
     the sign colour (`is-positive` / `is-negative`,
     `data-role="prediction-return"`); the excess
     (`data-role="prediction-excess"`) carries **none** — amended in the
     closing act (the UAT persona; board 02 judgment call 5 flipped): the
     excess is the figure the call is judged on, so a green „+2,2 Pp“
     beside „verfehlt“ read as a second verdict against the badge. The
     badge says the outcome, the sign the direction;
   - **the rationale** (`p.research-entry__body`) and **the research
     entry** it belongs to (`p.research-entry__meta`, a link to
     `?tab=research#research-entry-{id}`, „Research #1 · These“, the kind
     in the research log's own words).
4. **The empty state:** `p.empty-state` „Für dieses Wertpapier ist keine
   Prognose festgehalten. Festgehalten wird über die API oder MCP.“

### The status, by state

| State | Badge | Left edge |
|---|---|---|
| open | „offen · noch 145 Tage“ (`badge--neutral`) | the timeline's accent |
| open, past its day | „offen · wartet auf den Schlusskurs“ (`badge--neutral`) | accent |
| hit | „getroffen“ (`badge--thesis-intact`, the green outline; board 02 drew „Treffer“ — the closing act made it the state participle every other badge is, lower case) | `--color-positive` |
| missed | „verfehlt“ (`badge--retired`, muted, never red: a miss is an expected outcome, not a data fault) | `--color-border-strong` |
| not resolved | „nicht aufgelöst“ (`badge--undetermined`, dashed) | dashed `--color-border-strong` |

### The `app.css` rules (between `Sprint 26 V1 begin` / `end`)

After `.research-entry__body`: `.prediction-entry__claim` (wrapping flex
row, baseline), `.prediction-entry__p` (tabular, 700, no wrap) and its
label, `.prediction-entry__facts dd.num` (tabular, no wrap),
~~`.prediction-entry p.research-entry__meta` (`margin: 0`, the paragraph's
browser margins removed)~~ (since the polish pass below, `margin: 0` is
`.research-entry__meta`'s own, for every meta line),
`.prediction-entry__reason`, the three left
edges, and under 560 px the facts two abreast (`repeat(2, minmax(0,
1fr))`): the shipped facts grid stacks to one column under 480 px for the
thesis's long labels, which these four do not have. Every colour is a
token.

### #1365, the two lines of board 02 part 3

- **The delete confirmation** (the row menu's `data-confirm`) names
  „Prognosen“ among what blocks: „… Buchungen, Kurse, Termine,
  Research-Einträge, Prognosen und eigene Regeln blockieren das Löschen.
  …“ (ADR-0055 §2, `delete: :restrict`).
- **Removing a benchmark flag** where recorded predictions measure against
  the security: the inline note reads „{Name} ist keine Benchmark mehr. 13
  festgehaltene Prognosen messen weiter an ihr; eine neue Prognose kann
  sie nicht mehr als Benchmark nennen.“ (singular „1 festgehaltene Prognose
  misst …“), counted by `Predictions.count_measuring_against/1`. Without
  such predictions the shipped sentence stands alone. The security form has
  no benchmark field, so the line lives in the row action's note, not in a
  help text (the board's finding).

### #1365, the polish pass on the screen V1 touches (plan D-10)

Conformance repairs to the anatomy already stated; no new pattern.

- **A dialog opened from a row menu gives the focus back to the row's
  kebab** (#1340), as the #912 booking dialogs do (*Amendment 2026-10-03*,
  **Focus**): the menu item that opened it is gone when it closes, so the
  dialog names its return target in `data-focus-return`. „Kann nicht
  gelöscht werden“ and „Logo verwalten“ on Securities name the row's two
  kebabs, `#row-kebab-<id>` and `#phone-kebab-<id>`, whichever the width
  shows; „Kann nicht gelöscht werden“ on Accounts names
  `#account-kebab-<id>` or `#cash-kebab-<id>`; „Buckets bearbeiten“ on
  Buckets names `#view-kebab-<id>`. Esc, ×, Abbrechen and „Stattdessen
  stilllegen“ (a retired row stays listed) all land there.
- **A fact label breaks at a syllable** where the browser can hyphenate
  the page's language: the thesis and research facts' `dt` carries
  `hyphens: auto` (with `-webkit-hyphens`) beside `overflow-wrap:
  anywhere`, which stays the last resort for a browser without a
  dictionary for the page's `lang` (the test's headless Chromium is one,
  so the browser test pins the computed style and the `lang`, not the
  break). „Invalidierungsbedingung“ at 1200 px breaks with a hyphen at a
  syllable, not as „…BEDINGUN / G“.
- **A Termine entry's meta line** (`security-events-tab`, rows): the
  source link and the last-checked day joined by „ · “, as every meta line
  in the app joins its facts („Quelle · Zuletzt geprüft 04.11.2026“); a
  paragraph with no margins of its own, the entry's gap spacing it; absent
  when the entry has neither.

### Stated, not settled here

- **The benchmark's missing close names both days.** The board's sentence
  names one date; the read's reason `no_benchmark_close` does not say
  whether the start or the end close is missing, so the sentence names
  the day made and the resolution day („… vor dem {Start} oder dem
  {Ende} …“). `no_fx_rate` likewise reads „Für den Tag eines Schlusskurses,
  den die Prognose braucht, ist kein Wechselkurs nach EUR gespeichert.“
  without a date or currency. Naming the side is a change to the read.
<!-- Sprint 26 V1 end -->

<!-- Sprint 26 V2 begin -->
## Amendment 2026-11-06 — Vermögen → Prognosen: the calibration report *(Sprint 26 V2, idea F1; board `mockups/ux-design-2026-11-06-sprint26-f1`, part 2, pick A; ADR-0055 §4)*

The calibration report lives on Wealth's seventh tab, „Prognosen“
(English "Predictions", `/predictions`), with the target glyph (`:target`,
three concentric circles no other destination carries). Built in
`PortfolixirWeb.PredictionsLive`; the report is
`Predictions.calibration_report/2` and the list
`Predictions.list_with_resolution/2`, the reads
`GET /api/v1/predictions/calibration` and `GET /api/v1/predictions` answer
from, so the page and the agent state the same figures (LiveView tests
compare them for the same filter). The tab does not depend on the view:
the subtitle says so, „Wie gut die festgehaltenen Prognosen getroffen
haben · über alle Wertpapiere, unabhängig von der Ansicht“. The page
writes nothing and proposes nothing (ADR-0055 §§2, 6).

### Placement and URL

`AppShell.wealth_tabs/1` gains the seventh entry; the sidebar's Wealth
entry stays current on `/predictions`. The state is the URL: `author`
(`operator` | `agent`), `model` (a model an agent named) and `status`
(`open` | `due` | `resolved` | `unresolved`); a chip click patches it, so a
filtered report can be linked and a reload keeps it. An unknown value
reads as no filter; nothing is made an atom.

### Anatomy, top to bottom

1. **The filter chips** (`#prediction-filters.filter-chips.prediction-filters`):
   the family „Urheber“ with „Alle“, „Operator“, „Agent“, then „Modell“
   with one chip per model an agent has named
   (`Predictions.list_models/0`, the model in `<bdi>`); a second click on
   the pressed model chip clears it. Chips are toggles with `aria-pressed`.
   They narrow everything below.
2. **„Kalibrierung“** (`section#prediction-calibration.kpi-band`), the
   heading's meta „· 12 aufgelöst · 7 offen · 2 nicht aufgelöst“, its ⓘ
   with six sentences (the Brier formula with the reference, the standard
   error's estimator, sharpness, the hit rate beside the mean stated
   probability, what counts in no score, the resolution with the staleness
   bound read from the computation basis). Four compact cards
   (`.stat.stat--compact`):
   - „Brier-Score“ `0,186 ± 0,041` (the standard error in the value's
     suffix), sub „± Standardfehler · Referenz 0,25 = immer 50 % ·
     niedriger ist besser“, the reference from the read;
   - „Schärfe“ `0,17`, sub „Ø Abstand der Wahrscheinlichkeit von 0,50 · 0
     = immer 50 %“;
   - „Trefferquote“ `66,7 %`, sub „± 14,2 Pp Standardfehler · Ø angegeben
     66,7 %“;
   - „Aufgelöst“ `12`, sub „7 offen und 2 nicht aufgelöst zählen in keinem
     Score“.
   A standard error the read leaves null (one resolved call) reads „± —“,
   never „± 0“. Then `p.summary-basis` „Grundlage: jede aufgelöste
   Prognose einmal, Wahrscheinlichkeit und Ergebnis wie im Tab „Prognosen“
   des Wertpapiers.“
3. **„Nach Wahrscheinlichkeit“** (`div.prediction-bands`,
   `data-state="too_few" | "table"`). While no band has the read's
   `minimum_band_count` (20): `p.prediction-bands__why` „Eine
   Trefferquote je Band zeigt sich erst ab 20 aufgelösten Prognosen im
   Band; bisher erreicht keines 20. Bis dahin trägt der Brier-Score mit
   seinem Standardfehler die Aussage.“ and one count line
   (`p.summary-basis.prediction-bands__counts`) „Aufgelöst je Band:
   0,50–0,59: 2 · 0,60–0,69: 5 · …“. From the first band at 20, the table
   Band · Aufgelöst · Ø angegeben · Trefferquote, a band below 20 reading
   „zu wenige · 14 von 20“ (`span.prediction-too-few`).
4. **„Nach Urheber und Modell“** (`#prediction-groups-table`): Operator
   „—“, Agent „alle Modelle“, then each model, indented and muted
   (`tr.prediction-groups__model`); columns Aufgelöst, Brier-Score ± SE,
   Schärfe, Trefferquote ± SE (the error in „Pp“, „66,7 % ± 14,2 Pp“, as
   the card says it; closing act), Ø angegeben — the read's `groups`.
5. **„Alle Prognosen“** (`section#prediction-list`): status chips
   (`#prediction-status-chips`) „Alle 21 · Offen 7 · Fällig 1 · Aufgelöst
   12 · Nicht aufgelöst 2“, each count in `span.filter-chip__count`;
   „Fällig“ is the API's `due_before` today. The table
   (`#prediction-list-table`), newest first, one
   `tr[data-role=prediction-row]` per call: „Abgegeben · Urheber“ (the day
   made over the author and model), „Wertpapier · Aussage“ (the security,
   a link to its tab `?tab=predictions`, over the claim), „Wahrsch.“,
   „Stand“ (the security tab's badge; a call not resolved adds its reason
   word below), „Überrendite“ (once resolved, else „—“; no sign colour,
   as on the security's tab).
   No filter match: „Keine Prognose passt zu diesem Filter.“
6. **The empty page**, with no prediction stored at all: „Noch ist keine
   Prognose festgehalten. Festgehalten wird über die API oder MCP.“, no
   cards, no list.

### Under 560 px *(UX-DR27)*

The groups table and the list table give way to two-line rows
(`#prediction-groups-phone-rows`, `#prediction-list-phone-rows`). A group
row: the author and model over „3 aufgelöst · Schärfe 0,22 · Ø angegeben
71,7 %“, the Brier score ± SE right, the hit rate under it. A list row:
the security (linked) over the claim with its probability and the made
line; right, the excess once resolved or „noch 145 Tage“, and under it
the status („getroffen“, „verfehlt“, „offen“, „wartet auf Schlusskurs“ or
the reason). The chip rows wrap, as every `.filter-chips` row does.

### The `app.css` rules (between `Sprint 26 V2 begin` / `end`)

The 560 px block hiding `#prediction-list-table-wrap` and
`#prediction-groups-table-wrap`; `.prediction-filters` (`--space-4`
below); `.prediction-bands`, `.prediction-groups` (`--space-5` above, a
grid with `--space-2` gaps) and their `h3` (`margin: 0`);
`.prediction-bands__why` (72ch, 13 px); `.prediction-too-few` (muted,
12 px); `.prediction-groups__model td:first-child` (1.75 rem indent,
muted); `.filter-chip__count` (muted, tabular, 0.4 em before); the list's
fit to its wrapper (`min-width: 0`; the name cell a 14 rem floor that
wraps anywhere; figures never wrap; the words and the reason on lines of
their own); the phone rows' two tracks (no logo). Every colour is a token.

### Stated, not settled here

- **No `resolves_on` range chips.** The read takes `from` and `to`; the
  board drew no control and nothing on the page needed one.
- **„Fällig“ counts through the due read**, a third read beside the
  report and the list; the page stays a reading of the API's reads rather
  than counting open calls past their day itself.
<!-- Sprint 26 V2 end -->

## Amendment 2026-11-06 — "After the sale": what each sale missed *(Sprint 26 V3, I18 modes 1 and 2, FR-50; board `mockups/ux-design-2026-11-06-sprint26-i18`, pick C)*

The human view of `GET /api/v1/sales/hindsight` and the MCP tool
`portfolixir.sales.hindsight`. Built in `PortfolixirWeb.SaleHindsightSection`,
one LiveComponent both pages mount; the figures are
`Portfolixir.Portfolios.Performance.SaleHindsight.report/1`'s, the function
the API answers with, so a figure on the screen is the API's for the same
comparison (a LiveView test compares them).

### Placement

- **Cash flow → Trades** (`/cashflow?tab=realized`): `section#sale-hindsight`
  (`.workspace-section.hs-section`), after `#realized-trades` and before
  „Realisiert je Periode“. All sale bookings of every depot.
- **A security's Trades tab** (`/securities/:id?tab=trades`):
  `section#detail-sale-hindsight` (`.hs-detail-section`), the last child of
  the tab panel, under the closed trades' basis line; filtered with the
  read's `security_id`, without the security column.
- **No sale, no section**: a read with no row renders an empty, hidden
  placeholder, so a security never sold carries no empty block.

### Anatomy, top to bottom

1. **The head.** On Cash flow an `h2` „Nach dem Verkauf“ over the basis
   line `.summary-basis.hs-basis` „Kursentwicklung je Verkauf in EUR · ab
   dem Verkaufstag · eine Zeile je Verkaufsbuchung“ with the ⓘ at its end;
   on the security page `div.section-title` with an `h3` and the ⓘ
   (`.metric-tooltip--section`). The ⓘ (`data-role="hindsight-info"`)
   carries the computation basis in six clauses, the first, a blank line,
   then one per line: the spans in EUR from the sale day; the start close
   (the sale day's or the last one before it, at most 7 days older, the
   booked price beside it and in no figure); a price return, distributions
   not booked; a benchmark measured the same way and a fixed rate
   compounding daily; a span after today running, a missing close or rate
   named and never estimated; one row per sale booking, not per FIFO lot.
2. **The chooser** `.hs-controls` (`data-role="hindsight-compare"`): the
   muted label „Vergleich“, the shipped segmented control „Ohne · Fester
   Zins · Wertpapier · Anschlusskauf“ (the last R3's mode 3, below) as
   links that patch the address, and the one field
   the chosen kind needs: „Fester Zins % p. a.“ with „Anwenden“ (a text
   field, `inputmode="decimal"`, `.num`, read by `DecimalInput`, bounded by
   the Wealth page's rate bound, `BenchmarkScope.rate_from_percent/1`), or
   the select of the securities flagged `is_benchmark` (ADR-0046), or the
   shipped hint „Noch keine Benchmark-Wertpapiere — eines auf der Seite
   Wertpapiere markieren.“ when none is. A rate the bound refuses or that
   does not read as a figure is named under the chooser in a `role="alert"`
   hint („Kein Zins zum Vergleichen: …“); the spans then show the
   security's own return, as with „Ohne“.
3. **The table** `.data-table.hs-table` in `.hs-table-wrapper`, one row per
   sale booking, newest first. A group row names the four spans' lead
   figure („Nach dem Verkauf · Differenz zu <Name>“, „… · Differenz zu
   3,00 % p. a.“, „… · Kursentwicklung des Wertpapiers“). Columns:
   Wertpapier (a link to its Trades tab, the twin identifier where two
   rows' names read the same; not on the security page); Verkauf (the date
   over „quantity × booked price currency“); Startkurs (the close in EUR,
   „Schluss <date>“ where it is not the sale day, the close in its own
   currency where that is not EUR; or the muted dash over „kein
   Startkurs“); 1M · 3M · 12M · Bis heute („letzter Kurs“ under it).
4. **A span cell** `td.hs-span[data-span]`: the lead figure `.hs-lead`
   over its sub-lines `.stat__sub`, signed and coloured as every return,
   tabular figures:
   - compared: the difference over „+2,4% ggü. +1,1%“ (the security's
     return against the benchmark's or the rate's);
   - „Ohne“: the security's own price return, no sub-line;
   - not ended (`pending`): „läuft“ over „bis <end date>“, muted
     (`.hs-span--open`), no figure;
   - not measurable (`incomplete`): the muted dash (`.trade-pa--na`) over
     the reason in words („kein Startkurs“, „kein Endkurs“, „kein
     Wechselkurs“, „kein Benchmark-Kurs“), the long reason as the cell's
     title; where only the benchmark is missing, the security's own figure
     stays („+2,7% ggü. —“).
5. **Under 560 px** the table gives way to `ul.phone-rows.hs-phone-rows`:
   per sale its name, „Verkauf <date> · quantity × price“, the start
   close, and the four spans as a 2 × 2 grid (`dl.hs-grid`) of label over
   lead figure over sub-line, every figure the table row has; the chooser
   spans the row.
6. **The legend** `.summary-basis.hs-legend`: what the lead figure is („Je
   Spanne die Differenz zu <Name>, darunter Wertpapier ggü. Benchmark“)
   and „Kursrendite: Ausschüttungen nach dem Verkauf nicht enthalten“.
   Past the read's 100 rows a hint names the cut.

### The URL is the comparison

`hindsight=none|rate|security|reinvestment` (the last R3's mode 3),
`hindsight_rate=<percent>` and
`hindsight_benchmark=<id>`; a chooser link keeps its own parameter and
drops the others', and every other parameter of the page (its tab, its
filters, the locale) rides along as it came. Without `hindsight` the
section compares with the first flagged benchmark, or with nothing when
none is flagged. A link handed over opens the same comparison.

### What it never says

No word on whether a sale was right or early, no colour on a row, no
ranking and no sum of what the sales missed (AGENTS.md: no advice); a
LiveView test refuses the verdict words in both languages. No second
benchmark, no distributions, no latent tax.

### Mode 3: „Anschlusskauf“, what a switch cost *(Sprint 26 R3; I18 mode 3, ADR-0057 §6; board frame `m3`)*

The chooser's fourth choice, beside „Wertpapier“, not a block of its own:
it compares the same rows over the same four spans. The figures are the
same report's with `include: [:reinvestment]`, the read
`GET /api/v1/sales/hindsight?include=reinvestment` answers with (a
LiveView test compares a span's difference, both sides and the cost line
with the API's for the same sale).

1. **The address** `hindsight=reinvestment`; its link drops the rate and
   benchmark parameters. An unknown `hindsight` value (misspelled, another
   case, empty) is the default comparison, never an error.
2. **The group head** „Nach dem Verkauf · Differenz gewechselt − behalten,
   in EUR“; the third column is **„Angelegt“** instead of „Startkurs“: what
   the matched buys took, in the sale's cash-account currency, over „94,3 %
   des Erlöses“ (the read's `share_of_proceeds_matched`).
3. **A span cell**: the lead figure is the difference in EUR, signed and
   coloured as every amount (`.hs-lead` with its `.value-suffix` „EUR“),
   over „behalten <kept>“ and „gewechselt <switched>“ and, where the sale
   paid taxes, „Steuern zugerechnet <±taxes>“: the read adds the sale's
   taxes back to the switched side (ADR-0057 §3), so the three lines add up
   to the lead. The cell's title is that span's cost line. `pending` reads
   „läuft“ over „bis <date>“ as in modes 1 and 2; `incomplete` the muted
   dash over the reason („kein Endkurs“) and the side it is missing on
   („gewechselte Seite“ / „behaltene Seite“), the long
   reason as the title.
4. **The detail row** `tr.hs-detail[data-role="hindsight-detail"]` under a
   matched sale (`tr.hs-has-detail` gives up its bottom border to it), one
   cell across the row, muted 12 px:
   - `.hs-detail__buys`: „Erlös angelegt in: **<Name>**, gekauft <date> (5
     Tage nach dem Verkauf), 400,00 EUR; **<Name>**, gekauft <date> (14 Tage
     nach dem Verkauf), anteilig 610,10 von 655,00 EUR“ — „am Verkaufstag“
     for a buy on the sale's date; the first buy's days are the read's
     `days_to_first_buy`; „anteilig“ where the sale paid part of the buy;
     amounts in the cash account's currency;
   - `.hs-detail__costs`: the cost line of the latest span the read
     measured, named by it: „Bis heute · Gebühren, in der Differenz:
     12,40 EUR · Steuern des Verkaufs, der gewechselten Seite zugerechnet:
     110,78 EUR · Erträge der Käufe, nicht addiert: keine“ (EUR at the
     span end's rate; „keine“ for nothing). No line while no span is
     measured.
5. **No match**: the „Angelegt“ cell is the muted dash and one cell
   `td.hs-nobuys` across the four spans names the reason in words:
   „Keine Anschlusskäufe gefunden: kein Kauf vom Verrechnungskonto des
   Verkaufs binnen 30 Tagen ab dem Verkaufstag“ (`no_buy_within_30_days`),
   „… die Käufe binnen 30 Tagen bezahlte der Erlös eines früheren
   Verkaufs“ (`proceeds_taken_by_earlier_sale`), „… der Verkauf hat kein
   Verrechnungskonto oder keinen darauf gebuchten Erlös“
   (`no_cash_account`).
6. **Under 560 px** each phone row reads „Angelegt <amount> · <share> des
   Erlöses“ in place of the start close, the 2 × 2 grid of the mode-3
   cells, then `p.hs-detail-phone` with the buys and the cost line; a sale
   with no match shows `p.hs-nobuys--phone` with its reason in the grid's
   place.
7. **The ⓘ** adds three clauses after a blank line: the rule (the buys from
   the sale's cash account up to 30 days after it take the proceeds in date
   order, the last one pro rata), the two sides (kept scaled to the part
   invested, price only; switched the bought position, cash before the
   buy), the costs (fees inside, the sale's taxes apart and added back,
   both sides before tax, income named, not added). **The legend** „Je
   Spanne gewechselt − behalten in EUR, beide vor Steuern · Kursrendite: …“.

**Deviations from the board, with their reasons:** the fees are one figure,
„Gebühren, in der Differenz: 12,40 EUR“, not split into „Verkauf“ and
„Käufe“, because the read states `fees_inside` as one figure and the page
holds none of its own; the taxes read „der gewechselten Seite
zugerechnet“, not „nicht in der Differenz“, because ADR-0057 §3, signed
after the board, adds them back to the switched side, so the cell's
three lines add up to its lead; the cost line names its span, because the
read gives fees, taxes and income per span (in EUR at the span end's rate,
income growing with the span).

The same rule as modes 1 and 2: no verdict word, no colour on a row, no
ranking and no total over all switches (ADR-0057 §5); the LiveView test
refuses the verdict words in mode 3 in both languages.

### The `app.css` rules of the pick

Board 03's `proposal.css` without option B's rules, at the end of `app.css`
under "After the sale" and, for mode 3 (R3), under "After the sale, mode 3":
`.hs-nobuys` with its border before the spans, `.hs-has-detail`,
`.hs-detail` with `.hs-detail__buys` and `.hs-detail__costs`, the bold
security names, and `.hs-detail-phone` / `.hs-nobuys--phone`. Modes 1
and 2: `.hs-controls` and its label and
field; `.hs-basis`; the table fitting its wrapper and its group head
(`.hs-grouprow`, `.hs-group`, `.hs-th-sub`, the border before 1M);
`.hs-lead` and its sign colours; `.hs-span--open`; `.hs-legend`;
`.hs-detail-section`; the phone rows and `.hs-grid`, and the 560 px block.
Every colour is a token.

## Amendment 2026-11-06 — The cascading deletes say what they remove *(Sprint 26 V4, idea F21; board `mockups/ux-design-2026-11-06-sprint26-f21` (board 04), pick A "counts only"; issue 894; plan D-6, D-8)*

Sprint 25 built the agent's half of F21: `dry_run=true` on the delete of a
classification, a category and a view runs the real delete in a
transaction that always rolls back and answers, per kind, the count and
the ids it would remove, or the refusal (`Portfolixir.DryRun`). This is the
screen's half. The three deletes stop asking with the browser's
`window.confirm` (`data-confirm`), which named no count, and join the
booking delete's dialog (above, "Deleting a booking"). Built in
`PortfolixirWeb.DeletePreviewDialog` (the dialog, its words, the dry run
and the held delete), `ClassificationsLive` (the tree head's **Delete
classification**, the index row menu's **Delete**, a category's **×**) and
`BucketsLive` (a view's row menu **Delete**).

### The dialog *(conformance: the booking delete's anatomy, unchanged)*

- **Shape.** A native dialog element `#delete-preview-dialog.modal
  .booking-delete-dialog` on the `ModalDialog` hook, `data-close-event`
  `cancel_delete_preview` (Escape, the ×, Cancel): 460 px, under 720 px the
  merge dialog's bottom sheet with the stacked band foot, through the
  `.booking-delete-dialog` selector lists — membership, not a copy.
- **① The subject box** (`.booking-delete__subject`) names what was chosen
  the way the list it was chosen from names it, and never an amount:
  - a classification: its name over "6 Kategorien · 2 Ebenen" (the index
    row's counts);
  - a category: its name over "Kategorie in Strategies", its positions
    (the tree row's count) on the right;
  - a view: its name over its rule as the row's chips read ("Alles · außer
    Crypto", each bucket name in its own `<bdi>`), its positions over its
    accounts on the right.
- **② What the delete removes**, read from the dry run when the dialog
  opens (`.delete-preview`): the lead "Das Löschen entfernt:"
  (`.delete-preview__lead`) and a bulleted list (`.delete-preview__list`),
  **one line per kind with its count, in a fixed order** — categories,
  security assignments, target plans, target weights, snapshots. A kind
  with 0 rows gets no line. The subject is in the box and gets no line; a
  category counts itself, so its first line names it: "„Stability“ und 1
  Kategorie darunter" (no line when nothing sits below it). A view's bucket
  sets (`view_include_buckets`, `view_exclude_buckets`) are the view itself
  and get no line. When nothing but the subject goes: "Sonst wird nichts
  mit gelöscht." (`.hint.delete-preview__nothing`). **Pick A**: counts
  only, no names ("F21 B" would add them); the names repeat what stands
  behind the dialog and grow with the data.
- **③ What stays**, one `.hint` per delete — a classification "Die
  Wertpapiere selbst, ihre Buchungen und Kurse bleiben.", a category "Die
  Wertpapiere selbst bleiben; in dieser Klassifizierung stehen sie danach
  unter „Nicht zugeordnet“.", a view "Die Buckets und ihre Zuordnungen
  bleiben." — then the journal sentence "Das Audit-Journal hält jede
  Löschung mit allen Werten fest; wiederherstellen lässt sich nichts
  davon."
- **④ The band foot**: Abbrechen (ghost, `autofocus`), the spacer, the
  danger button that names the act — "Klassifizierung löschen",
  "Kategorie löschen" (the catalogue's string the × carried as its
  `aria-label`), "Ansicht löschen". **One confirmation**: the three
  controls carry no `data-confirm`; the `layout_view.ex` note lists them
  with the booking delete as the exceptions to #765.

### The refusal, before the click *(ADR-0049 §8)*

A policy rule that reads the subject is the dry run's answer too, so the
dialog shows it when it opens, not after an OK: the same dialog with
`.confirm-delete-blocked`, titled "Kann nicht gelöscht werden", the box,
the securities' sentence "„name“ wird von eigenen Regeln gelesen:", the
rules as a list (`PolicyRuleReferences.rule`, each name linked to Wealth →
Risk in its view; `.confirm-delete-blocked .modal-body ul`: 18 px indent,
13 px, line height 1.55), the quiet reason "Eine Regel, die gegolten hat,
behält ihren Bezug als Teil ihrer Geschichte; darum bleibt das Löschen
gesperrt. Sie auf „Vermögen → Risiko“ zu beenden, stoppt ihre
Auswertung." — it does not promise that retiring frees the delete — and a
foot with "Schließen" only. The page's message band no longer carries
these refusals.

### The confirm holds to the list it showed *(decided on the board; "F21 ohne Abgleich" flips it)*

The confirm deletes only when the delete removes exactly the ids the
dialog showed: `Classifications.delete_classification/3`,
`delete_category/3` and `Buckets.delete_view/3` take `held_to:` the dry
run's answer and run `Portfolixir.DryRun.held_to/3` — read the ids, delete,
read what went, commit only on equality, in one transaction at the dry
run's REPEATABLE READ. Otherwise nothing is deleted and the dialog shows
the new state under an `attention` data note in the status region: "Was das
Löschen entfernt, hat sich geändert, während dieser Dialog offen war.
Nichts wurde gelöscht; der Dialog zeigt jetzt den neuen Stand." — the split
delete's changed shape. A rule added meanwhile turns the dialog into the
refusal with the same note; a subject gone meanwhile closes it with the
page's problem ("Diese Ansicht existiert nicht mehr.", "Nicht gefunden").

**A dry run that meets a concurrent change** (`concurrent_change`, not
drawn on the board) shows its own attention note instead of the list,
"Während der Prüfung hat sich etwas geändert, und nichts wurde gelöscht.
Erneut prüfen, um zu sehen, was das Löschen jetzt entfernt.", and a foot
of Abbrechen and "Erneut prüfen", which runs the dry run again.

### Nothing on the screen reaches the delete but the confirm *(plan D-8, carry-forward 2)*

Opening (`ask_delete_classification`, `ask_delete_category`,
`ask_delete_view`) runs only the dry run. The page keeps the open dialog
in its assigns; `confirm_delete_preview` acts on that dialog and only when
its `kind` and `id` name the dialog's subject and the dialog lists a
removal — no dialog, another kind or id, a value that is no id, or a
refusal confirm nothing. The former direct-delete events
(`delete_classification`, `delete_classification_row`, `delete_category`,
`delete_view`) are gone and reach the page's catch-all.

### After

A classification deleted returns to the index; a category deleted says
"Kategorie gelöscht" in the page's result slot and the tree's figures
follow; a view deleted says "Ansicht gelöscht".

### The `app.css` rules of the pick

After `.booking-delete-dialog .hint`: `.delete-preview` (no margin);
`.delete-preview__lead` (0 0 4 px, 13 px, `--color-text`);
`.delete-preview__list` (18 px indent, 13 px, line height 1.55,
`--color-text`; `li` `overflow-wrap: anywhere`, 2 px between items, the
marker `--color-text-muted`); `.confirm-delete-blocked .modal-body ul`.
Every colour is a token, so light and dark and the three accents follow.

## Amendment 2026-11-06 — The privacy mode *(Sprint 26 P1 and P2, idea I22, FR-51; board `mockups/ux-design-2026-11-06-sprint26-i22`, board 01 pick C „Nebelbalken“ by the owner, board 02 „charts in the privacy mode“; plan D-4, D-5)*

### The rule

While the mode is on, **every figure in a currency and every quantity** —
values, cash, cost, gains in a currency, net flows, prices and buy-in
prices, quantities, a zero included — is **one constant placeholder of a
fixed width**. **What stays:** percentages (returns, shares, allocation,
drift), dates, day counts, counts of positions, ratios (the wealth
multiplier, a correlation, an exchange rate, a risk-adjusted return). A
figure keeps its colour: the sign class is computed from the value, so
the bar is green or red where the figure was.

### Anatomy

1. **The switch** (`#privacy-mode`): the first control in the top bar's
   `.topbar-controls`, beside the appearance menu, a 32 px square like
   `.theme-menu-trigger`. Off: the eye icon, muted. On: the crossed-out
   eye, the accent (`.privacy-toggle.is-active`: accent ink, accent
   border, `--color-accent-soft` fill), `aria-pressed="true"`. Its name
   and title is „Beträge verbergen“ / "Hide amounts" in both states. It is
   a link (`role="button"`) to the page's own address with `?privacy=on`
   or `off`; the server remembers the choice in a signed cookie of this
   browser and answers with a redirect to the address without it, so the
   page reloads masked and a reload never replays a choice.
2. **The bar** (look C): `<span class=pf-mask role=img
   aria-label=verborgen></span>`, empty, `inline-block`, `width: 4.4em`
   (it grows with the font size only), `height: 0.7em`, a pill
   (`border-radius: 999px`), a left-to-right gradient of `currentColor` at
   32 % to 14 %, `filter: blur(0.08em)`, `user-select: none`. The board's
   placeholder digits under the blur are gone: the server sends no digit,
   so the bar holds none, and a selection copies nothing. Its attribute
   values are unquoted single words, so the markup holds no quote.
3. **Where markup cannot go** (a native tooltip, an attribute a hook
   reads, a chart's JSON payload, a sentence built as text) a hidden
   figure is the constant text „••••“. A template that prints such a
   sentence draws each one as the bar (`PrivacyMode.html/1`); the chart's
   tooltip and the sunburst's centre do the same in the browser
   (`Portfolixir.writeMaskedText`). The text never reaches the screen as
   text.
4. **The source:** an attribute a script reads an amount from
   (`data-count-to`, a month's `data-total`) is left out in the mode, and
   the count-up shows the bar without counting.

### Charts *(board 02)*

- **An axis in a currency becomes percent of the window's start**, on the
  server: `SecurityChart` draws an `:absolute` series in its percent view
  (re-based on the first value, the 5 % padding of its span unchanged),
  never a relabelling in the browser. A window that opens at zero or below
  (a buy booked before its money) re-bases on the first value above zero,
  as the stacked chart's index does, and one with no such day draws its
  line without tick labels: a percent of zero would print the amounts
  themselves as „%“, and one of a negative value turns the axis over
  (Sprint 28, S6 lens of the closing act).
- **Wealth → Performance, „Wert (%)“:** the series' button reads „Wert
  (%)“, a `.hint` line under the chart (`data-role="perf-privacy-basis"`)
  says „Im Privatsphäre-Modus zeigt die Achse den Wert in Prozent des
  Werts am Fensterbeginn, Ein- und Auszahlungen eingeschlossen; die Rendite
  zeigt TTWROR.“ (on a later base it names that day, „… am [date], dem
  ersten Tag, an dem er über null liegt, …“; with none, „… trägt die Achse
  keine Beschriftung: Der Wert liegt an keinem Tag des Zeitraums über null
  …“), and the tooltip reads „+9,0% · Wert +12,3%“ (TTWROR first), in
  percent of the same base. The TTWROR series keeps its axis; its tooltip and the badge keep
  their shape with the amount as the bar.
- **A security's chart:** its „Prozent“ toggle is pressed and disabled,
  titled „Im Privatsphäre-Modus immer an“, the log scale disabled with it;
  the small curve on the Übersicht tab follows the same rule. The pane
  head's last price and the moving averages are prices and are bars. A
  trade's tooltip line reads „Kauf [bar] zu [bar] EUR“, and its payload
  carries no quantity and no price.
- **Cashflow → Erträge:** the bars keep their heights (ratios); every
  amount in and under them is a bar; a bar's native tooltip keeps its year
  and series and drops „: amount“.
- **Charts already in percent** (Snapshots' comparison, Risk, Allocation)
  keep their axes.

### The audit journal *(closing act, finding S2)*

- **Stored values are figures too.** In a change line („price: [bar] →
  [bar]“) and in the fold „Gespeicherte Werte“ every value of a field that
  holds a figure in a currency or a quantity is the bar, a zero included:
  `price`, `quantity`, `fees`, `taxes`, the amounts of a booking
  (`gross_amount`, `security_amount`, `settlement_amount`), a quote's
  `close`, a bond's `face_value` and the tax records' stored figures
  (`PortfolixirWeb.Journal.Change.hidden_fields/0`). Inside a stored list or
  map (a quote write's rows, a merge's manifest) the same fields are bars
  within the JSON text. An empty value stays „—“.
- **What stays:** ids, dates, kinds, texts, and the stored ratios — a
  probability, a benchmark rate, a target weight, a rule's bounds, an
  exchange rate (`settlement_fx_rate`, as a ledger check shows it), a
  coupon rate and the tax rates — as stored (`shown_fields/0`). Each such
  row and line carries `data-figure="ratio"`, so the leak walk reads its
  raw decimal as the ratio it is. The fields are named, not guessed from
  the value (a stored value is a string); a test fails on any stored
  decimal field in neither list.
- **The screen only.** The page renders the journal and offers no raw JSON
  view and no download; `GET /api/v1/journal` and its MCP tool are
  untouched, as every API read is (plan D-4). A download, if one is ever
  added, is a deliberate act and is not masked.
- **Both switches link alike** (`PortfolixirWeb.PageAddress`): the
  language and the privacy switch link to the page's address
  (`@page_address`: path and query as written) with their own pair set,
  without a preference another site's link put into the address (a
  `view`, a `benchmark`; S7E-2), the preferences the page carries itself
  (a remembered view) kept, and a doubled leading slash read as one, never
  as a host (H26).

### The open states *(closing act, privacy lens)*

- **A fixed figure in a drawer is the bar, never a field's value.** The
  notes-only drawer („Bearbeiten“ on a kind the screen does not book) shows
  the booking's facts as disabled fields; a figure among them — an amount,
  a quantity, a price, taxes — is, in the mode, a static element of the
  disabled field's box (`.booking-fact-static`, `data-fact` naming the
  field) holding the bar, since an input's value can only hold the bar's
  markup as text. The facts that are no figure keep their disabled fields.
- **A dialog's figures are bars, as the page's are.** The booking delete
  dialog's subject („[bar] EUR“, „[bar] × [bar] EUR“), the merge dialog's
  route line and each candidate's balance, the merge previews' duplicate
  pairs, „Ändert außerdem: …“ and flow lines, a quote's „gespeichert [bar]“,
  the import's correction lines and the done page's row descriptions: each
  string that carries a hidden figure is drawn through `PrivacyMode.html/1`.
  A sentence built around a stored name (`StoredText.isolate/2`) draws it
  so itself: its translated text is screen markup, while the stored name
  keeps its text.
- **A form's example holds no figure in the mode.** The balance dialog's
  field offers „4250,00“ as its example; beside a hidden balance it reads
  as that balance, so in the mode the field has no example.
- **The leak walk opens them** (`test/browser/privacy_leak_test.exs`,
  `open_states/0`): after the pages, each declared open state is opened by
  its own clicks and read as a page is — the transaction delete dialog, the
  booking drawer on a buy, the notes-only drawer, the depot and the
  cash-account merge dialogs, the balance dialog, the security logo dialog
  and an import preview with a warning row (the demo file
  `priv/demo/pp_csv_gesamtpreis_demo.csv`). A state that does not open
  fails the walk. A form that edits stored figures (the booking drawer, the
  balance dialog) keeps its values (below), so there an enabled control's
  value is not read; a disabled or read-only one's is, and so is everything
  else. In every state the bar's markup inside an attribute and the
  stand-in text on the screen fail the walk, and an amount written without
  its thousands dots („4250,00“) counts as one. A new dialog that shows
  figures joins the list.
- **A hidden quantity's unit word does not count it.** In English „1 unit“
  against „2 units“ would tell a hidden quantity of one; in the mode every
  quantity reads „[bar] units“ (`plural_count/1`). German „Stück“ has one
  form.

### The import preview *(closing act, privacy lens, S2)*

- **A parser warning quotes the file's figures; they are bars.** „Zeile 5:
  Gesamtpreis [bar] passt nicht zu Betrag [bar], Gebühren [bar] und
  Steuern [bar] (erwartet [bar]) — Zeile nicht übernommen“. The parsers
  write each message as before and name, by row, the figures it quotes
  (`Preview`'s `figures`: a cell as the file wrote it, a figure derived
  from the row, as the message writes it); the page hides each wherever the
  message holds it (`Format.figures_in/2`) and draws the box through
  `PrivacyMode.html/1`. The figures are never re-formatted, so with the
  mode off the warning reads as the file wrote it. A refused row's
  „bereits gebucht: …“ line draws the stored booking's quantity and amount
  as bars too, and the done page's refused rows read as the box does.
- **The clipboard gets the stand-in text.** „Kopieren“ copies the warnings
  as the box shows them, each hidden figure as „••••“: a clipboard holds no
  markup, and a pasted warning that names the row and the column is still
  useful, where a copy switched off in the mode would not be. The stand-in
  text reaches the clipboard, never the screen.
- **The import has no API route and no MCP tool** (ADR-0029), so the
  warnings exist on this page only; the mode touches no stored record.

### Stated, not settled here

- **Forms keep their values:** a form that edits a stored figure opens
  with the real value; a masked input would either submit the mask or have
  the operator retype every figure blind. Flippable: „I22 Formulare
  verbergen“ (the edit entries then close while the mode is on).
- **The bar in a table can read as a loading state** (board 01's known
  weakness of C); the pressed switch in the top bar says the mode is on.

## Amendment 2026-11-07 — Vermögen → Bestände: the stacked value chart *(Sprint 27 S3, idea I23, FR-53; idea board `mockups/ux-design-2026-11-06-ideas-i23-i24/01-stacked-chart`, variant A; plan D-4, D-5)*

The performance section's **Value** series splits into bands by what the
value is made of. `PortfolixirWeb.Portfolio.StackedChart` draws it from
`Portfolixir.Portfolios.Performance.Bands`, the read the API (`…/performance/bands`)
and the MCP tools answer, for the section's period and the page's view.

### Placement and URL

- The **bar** stands between the period badge and the chart, in the Value
  series only; the TTWROR series shows none. *Amended 2026-11-09 (Sprint 28
  S4, FR-57; board `mockups/ux-design-2026-11-08-sprint28/03-ttwror-levels`):*
  the bar stands in both series, and the TTWROR series draws a level as
  lines (below, "The TTWROR series").
- Every choice is a link that patches the address: `level=total|category|security`
  (always named, since „Kategorien“ is the screen's default, FR-56),
  `tree=<classification id>`, `category=<id>|unclassified` (the filter, at
  every level), `sort=change`, each only when not the default, in that
  order. *Amended 2026-11-19 (Sprint 30 W1, I43):* `axis=zero` („ab 0“)
  right after the level, only when chosen; every link of the bar keeps it,
  so a way through *Categories* back to *Total* finds it, and any other
  value reads as the default. A link to a stacked level opens the Value series, so a link handed
  over reopens the same stack, filter and level. *Amended 2026-11-09
  (Sprint 28 S5, #1432, plan amendment D-A1):* the period rides the
  address too, last: `period=` for a token, `year=` for a calendar year,
  `from=` and `to=` for a custom range (1 year names none), so every link
  of the bar, the breadcrumb and the bands keeps it; the browser remembers
  the last pick (the `PeriodMemory` hook), never the server.
- *Amended 2026-11-09 (Sprint 28 S2, FR-56, I29; board
  `mockups/ux-design-2026-11-08-sprint28/02-stack-filter` ① to ④; plan D-6):*
  **a click sets a filter and keeps the level.** Before, a click on a
  category opened it at the securities level. Now a category's band or
  legend row, and the unassigned rest's („Nicht zugeordnet“), patch
  `category=` and leave `level=` as it was; a level chosen with a filter
  keeps it. Cash, „Sonstige“, „‹Name› (direkt)“ and the filter's own band
  (a category without sub-categories) set nothing. At *Total* with a
  filter the chart is the filter's own band, the bands read's `level=total`
  with `category_id`; without one it is today's value chart.

### Anatomy, top to bottom

1. **The bar** (`.stack-bar`): the breadcrumb on the left
   (`.stack-crumbs`), then the controls on the right: **Level** (Total ·
   Categories · Securities) as the app's segmented control,
   **Classification** as a select (at the category level, and at the
   securities level with a filter), **Sort** (Size · Change). At *Total*
   without a filter the bar holds the level alone, and the chart under it
   is today's value chart, byte for byte. *Amended 2026-11-19 (Sprint 30
   W1, I43; board `mockups/ux-design-2026-11-15-sprint30/01-axis-start`,
   answer C):* in the Value series the bar holds the level and **Axis**
   („Ausschnitt · ab 0“), and the chart is today's value chart at
   „Ausschnitt“, byte for byte, plus the axis-break mark (the amendment of
   2026-11-19, "Where the axis starts"). *Amended 2026-11-09 (Sprint 28
   S2):* the breadcrumb is the filter's path through its tree, „Alle
   Kategorien“ › each ancestor › the filtered category (or „Nicht
   zugeordnet“), every step but the last a link that leads one level up and
   keeps the level; without a filter it reads „Alle Kategorien“ at both
   stacked levels, the board's root. The bar is the first user of
   "Labelled controls start on one edge" (Amendment 2026-11-08): `.stack-bar`
   is the container `stack-bar`; at most 760 px of its own width the
   controls become a two-column grid (`max-content` labels, controls from
   one edge, the groups `display: contents`), A; at most 330 px every label
   stands above its control, B. Measured at 1200 px the German bar is one
   line (controls 698 px in a 924 px bar); at 390 px A holds, every control
   from one edge (`test/browser/closing_act_layout_test.exs`). *Amended
   2026-11-12 (issue 1435, Sprint 29 L1):* the bar is the shared control
   bar (`PortfolixirWeb.ControlBar.bar/1`, its anatomy under the amendment
   of 2026-11-08), fold 760 and floor 330 (340 since PR 2's closing act,
   board 06 ⑭; fold 780 and floor 380 since its measure in the fallback
   font, board 06 ⑮), the container `control-bar`; it
   renders the same elements and lands every label and control on the same
   pixel as before (`stacked_chart_bar_test.exs`,
   `test/browser/control_bar_test.exs`). *Amended
   2026-11-12 (the owner's report of 2026-11-11):* the breadcrumb stands on
   a line of its own above the controls, and the controls start at the
   bar's left edge at every level, no longer on the right. With the
   breadcrumb beside them and the bar spread between the two, the level's
   control stood at the right edge at *Total* and jumped to the left one at
   *Categories* wherever the bar wrapped (a tablet's width). At *Total*,
   where there is no path, no breadcrumb is rendered; a switch to a
   stacked level adds its line above and leaves the controls' edge where it
   was (`stack_bar_switch` in `test/browser/closing_act_layout.js`).
2. **The bands** (`svg.stack-chart`, 960 × 320 like the shared chart, the
   same axes and padding): one filled area per band, the first band of the
   sort at the bottom (the largest value on the window's last day, or the
   largest change without flows). „Sonstige“ is always the last band, on
   top of the stack, whatever the sort and its size: it is the rest, never
   a peer of the bands it summarises, so it never takes the base where the
   largest band belongs (closing act, design critic D4). A negative band (an overdrawn account)
   stacks downwards from zero, so the bands always add up to the day's
   value. A filterable band is clickable (above); its `<title>` names the
   band, value and share (in the privacy mode the band and share). *Amended 2026-11-09 (Sprint 28 S2, #1426; board
   02 ⑤ and ⑥):* **a band that changes sign** inside the window no longer
   sweeps diagonally through the bands between. Every band draws its part
   above zero and its part below zero as separate areas (the second
   `path.stack-band--negative`, `data-part="negative"`, at
   `fill-opacity: 0.75`, a little lighter) *(Replaced by the amendment of 2026-12-09: the
   part below zero takes the same wash as the part above)*; a band that
   changes sign is
   drawn first, next to the zero line, so its two areas meet there, and
   the zero line (`.chart-zeroline`) is drawn whenever the axis goes below
   zero. No band's edge crosses another's on any day, pinned on the SVG the
   page emits. The legend and the API keep their order; „Sonstige“ stays on
   top whatever its sign. *Amended 2026-11-12 (Sprint 29 P2, idea I33;
   board `mockups/ux-design-2026-11-12-sprint29/05-translucent-bands`):*
   **the bands are slightly translucent**: `.stack-band` fills at
   `fill-opacity: 0.8`, so the grid shows through. The part below zero is
   set explicitly to `fill-opacity: 0.6`, since its `fill-opacity` replaces
   the base's on the same path rather than multiplying it (0.75 would leave
   it nearly as strong as the part above). A clickable band's hover keeps
   `opacity: 0.85`, which multiplies with the fill and lands at 0.68. The
   same in both themes and in the privacy mode, which hides no band.
   *Replaced by the amendment of 2026-12-09 (Sprint 38 K3): every band is a wash
   at `--chart-part-wash` (45 %) with its edge in the full colour, the
   hover `--chart-part-hover`, drawn on `ChartPlot.frame/1` with its
   values in a gutter beside the plot, at 12 px in the interface's type.*
3. **The legend as a table** (`#stack-legend`), beside the chart from
   900 px of the section's width (a container query), under it below:
   swatch and name, **Value** on the window's last day, **Share**,
   **Change** („Veränd.“, `pgettext("stack column", …)`; the sort reads
   „Veränderung“, D3) in its sign colour. It reads like the stack, the top
   band first, so „Sonstige“ is its first row. A category's name is the
   drill link, followed by an accent "›". Under 560 px it stays a table
   whose name cell wraps (`display: table; white-space: normal` in the
   phone block), so the figures stay beside the name (D2). *Amended
   2026-11-12 (Sprint 29 P2, I33):* its swatches sit at `opacity: 0.8`,
   the bands' own, so each still matches its band
   (`.stack-legend:not(.lines-legend) .stack-swatch`); the TTWROR lines'
   legend keeps its swatches opaque, as its lines are. *Replaced by the amendment of 2026-12-09:
   a swatch carries the band's full colour (rule 2).*
4. **The basis line** *(amended 2026-11-09, Sprint 28 S2; #1366, plan
   amendment D-A4, board 07 ② and ③; I1)*: one line,
   `[data-role=stack-basis-line]` — what the chart shows („Marktwert je
   Kategorie von „Strategie““, „… je Wertpapier von „Aktien““, „… von
   „Aktien“ je Unterkategorie“, „… dessen, was „Strategie“ keiner Kategorie
   zuordnet“), the window, „berechnet …“ — and the section's ⓘ at its end
   (`AppShell.section_info`), which holds the method one sentence per line:
   the market value at each day's close in the base currency; what the
   bands hold (cash and the unassigned rest as bands of their own, or a
   filter's sub-categories over their subtrees and „‹Name› (direkt)“);
   change without deposits and withdrawals; the order; the merge into
   „Sonstige“ when it happened; the parts below zero when there are any;
   what a click does when a band is filterable; what the privacy mode's
   axis reads when it is on; and, with a benchmark chosen, that benchmarks are drawn in
   the % (TTWROR) series only (UX-DR26; one „%“, the string printed „%%“
   before). The section's own window line under the figure
   (`performance-basis`) is not repeated under a stack.

### Colours *(the owner, 2026-11-07)*

- A category: the colour the **allocation sunburst** draws it in for the
  same tree and view: its own colour, else the palette in the order the
  allocation lists its rows. One module (`PortfolixirWeb.Portfolio.CategoryColors`)
  serves both. The bands read's `tree_index` (the position in the stored
  tree) is **not** that order (the sunburst skips categories with no value
  and no target), so the chart takes the sunburst's colour and uses
  `tree_index` only for a category the sunburst does not draw.
- A drilled category's securities (and the securities level): the palette's
  hues in order of size, the largest first, whatever the sort; never shades
  of the category's colour.
- *Amended 2026-11-09 (Sprint 28 S2, plan D-6, board 02 ②):* under a
  filter, the sub-categories take the palette's hues in order of size as
  the securities do, and „‹Name› (direkt)“ the hue after them, the last in
  use, whatever its size; the filter's own band (a category without
  sub-categories, or the total's line) the first.
- Cash: the cash colour `#0ea5e9`; the unassigned rest: the sunburst's grey
  `#9ca3af`, named "Unassigned" as on the sunburst.
- „Sonstige“ ("Other"): the token `--color-chart-other`, `--color-text-muted`
  in the light theme and `--color-text-subtle` in the dark one, the neutral
  slate that stays apart from the unassigned grey in both themes.

### The privacy mode *(I22)*

*Amended 2026-11-09 (Sprint 28 S6, #1433, plan amendment D-A2, signed by
the owner; board `mockups/ux-design-2026-11-08-sprint28/06-privacy-stack`
②):* **the stack keeps its shape.** The picture is the value mode's,
coordinate for coordinate: the same bands, the same areas below zero, the
same plot range. Only the labels and the axis lines change: each axis tick
reads as a whole percent of **the bands' total on
the window's first day** (100 %), with a filter the filtered bands' total,
as Sprint 26's rule reads every axis in a currency (board 02; the „Wert
(%)“ line). Where that total is not above zero (a buy booked before the
money that pays it, an empty start), the ticks read in percent of the first
day whose total is, and the ⓘ names that day; where no day's total is
above zero, the ticks carry no label (the lines stay) and the ⓘ says so.
*Amended in Sprint 28's closing act (design critic, D2; boards 02 ⑥ and
06 ②):* the axis reads **round steps**, 1, 2, 2.5 or 5 times a power of ten
in the axis's own unit, a currency unit or a whole percent, the ticks being
the step's multiples inside the plot, so **0 is labelled** whenever the
stack reaches below zero; the plot's range stays the data's, so the bands
are the value mode's coordinate for coordinate while the axis lines sit at
round percents (they would otherwise sit at round amounts, which the mode
must not show either). The TTWROR lines read the same steps.
The ⓘ's privacy sentence says what the axis reads. The legend drops the
Value column and keeps Share, the API's net share, and Change; the rows
carry no `data-end-value`, the bands' titles name the band and its share,
no amount. The same at every level, with a filter, and for a band that
changes sign. *What the mode still guards:* no amount, tick or tooltip
reaches the page; the shape shows ratios over time (a deposit as a step
of some percent), as every percentage the mode keeps does. The 100 %
stack of Sprint 27 (each day over its positive bands, the axis 0 % to
100 %, M3's share on that basis) is retired. The route backstop
(`privacy_mode_routes_test.exs`) and the browser leak walk open every level,
a filter and a band that changes sign with the mode on (plan D-8,
carry-forward 2; D-A2).

### The TTWROR series *(FR-57)*

*Amended 2026-11-09 (Sprint 28 S4, FR-57, I28, worked out by the owner on
2026-11-08; board `mockups/ux-design-2026-11-08-sprint28/03-ttwror-levels`
① and ②; plan D-6).* **„% (TTWROR)“ keeps the bar, the level and the
filter, and draws each band as a line**, not stacked, because returns do
not add up. `StackedChart.lines/1` draws the bands read's `scale=ttwror`
answer (S3): the same bands as the value series without cash, the
unassigned rest and „Sonstige“, at most eight by value on the window's
last day.

- **The address.** The series rides it as before, by the level: a level
  named opens the Value series, and `scale=ttwror` after the sort (before
  the period) the TTWROR series at that level. An address naming no level
  opens the TTWROR series at *Total*, today's line with its benchmarks, the
  bar above it with *Total* pressed; „Wert“ from there opens *Categories*,
  the Value series' default (FR-56). Once a level is named, a switch of the
  series keeps it, the filter, the tree, the sort and the period, and
  patches the address, so a reload and a link handed over reopen it.
- **At *Total* without a filter** the chart is today's TTWROR chart, byte
  for byte, the benchmarks over it. Every other state is the lines.
- **The lines** (`svg.stack-chart.lines-chart` in
  `figure#performance-figure-lines.stack-figure`, 960 × 320, the stack's
  axes and padding): one `g.stack-line` per band, `data-band` its key, a
  path of `stroke-width` 1.6 in the band's colour (the stack's colours, so a
  category looks the same in both series) over a transparent 10-unit hit
  stroke. **The bold line** (`.stack-line--bold`, 3 units, `currentColor`,
  drawn last so it lies on top) is the bands read's `parent`: the view's own
  TTWROR, exactly the series of today's chart, or under a filter the
  filter's band; at *Total* with a filter it is the only line. A path
  breaks where its line has no point: before a late start and after the band
  is sold out. The axis is in percent, a round step (1, 2, 2.5 or 5 times a
  power of ten), the zero line always drawn.
- **A late band's start is a dot** (`circle.stack-line-start`, r 3.2, its
  line's colour, a hairline in the chart's surface colour): a band whose
  line starts after the window's first day starts at 0 % on its first day
  with a value.
- **The legend** (`#lines-legend`, the stack legend's table): the bold line
  first, „Ansicht (fett)“ or „‹Filter› (fett)“, in bold type, then the lines
  in the read's order (by value on the last day, or by TTWROR with the sort
  „Veränderung“); two columns, the name and **TTWROR** in its sign colour,
  no value, share or change: the amounts are the Value series'. A late
  band's name is followed by „(ab ‹date›)“, muted. A category's name is the
  filter link with its accent „›“.
- **A click** on a category's line or legend row sets the filter and keeps
  the level, exactly as a band does in the Value series (`drill_stack`);
  the breadcrumb leads back. „Sonstige“ does not exist here; cash and the
  unassigned rest have no line.
- **The basis line and its ⓘ** follow the stack's (I1): „TTWROR je
  Kategorie von „Strategie““ (or „… je Wertpapier von „Aktien““, „… von
  „Aktien“ je Unterkategorie“), the window, „berechnet …“. The ⓘ holds the
  method in short sentences: each band's own time-weighted return, not
  stacked; its flows are its buys, sells, deliveries in and out, an inflow
  at the day's start and an outflow at its end; dividends and interest are
  no flow and in no line (a price return of the band's market value); a
  late band starts at 0 % at a dot; a day opening at or below zero (a
  short) adds no return (closing act, ML1); at most eight lines by value, none for
  the cash or the unassigned rest; the legend's order; which line is bold,
  and that the view's line counts every flow at the day's start while the
  bands count an outflow at its end (closing act, ML2);
  what a click does; and with a benchmark chosen, that benchmarks stand
  over the view's own line at *Total* without a filter.
- **The privacy mode** changes nothing here: every figure is a percentage
  (the privacy mode's rule keeps returns), the tooltips (`<title>`) name
  the band, its TTWROR and a late start's date, and no attribute carries an
  amount. The route backstop and the leak walk open the lines at each level
  and under a filter.

`app.css`: `.stack-line__stroke`, `.stack-line--bold`, `.stack-line__hit`,
`.stack-line[phx-click]` (pointer, a thicker stroke on hover),
`.stack-line-start`, `.lines-legend__parent`, `.lines-legend__since`.

### The `app.css` rules

`.stack-bar` (the container `stack-bar`, with `__group`: a label beside
its control while the bar is one line, and the two `@container stack-bar`
blocks for A and B), `.stack-crumbs`, `.stack-figure` (the container),
`.stack-figure__body`, `.stack-chart`, `.stack-band` (and `--other`,
`--negative`), `.stack-chart .chart-zeroline`, `.stack-basis`,
`.stack-legend`, `.stack-swatch` (and `--other`); the token
`--color-chart-other` in the four theme blocks. The axis labels take the
shared chart's rule (`.stack-chart .chart-axis-labels text`: muted, mono,
`calc(9px * var(--chart-upx, 1))`), the `ChartScale` hook writes
`--chart-upx` and `data-axis-inside` on `.stack-figure__chart` with
`ChartCrosshair`'s measurement (D1). *Replaced by the amendment of 2026-12-09 for
the Value series: its values and dates are `ChartPlot.frame/1`'s HTML
gutter and date row; the TTWROR lines keep this rule.* `.stack-legend__drill`,
`.stack-crumbs a` and the breadcrumb's current item draw the house focus
ring, and after a drill, or the way back, the focus moves to the current
item (`#stack-crumbs-current`, `tabindex="-1"`), never to `<body>` (D5).

## Amendment 2026-11-08 — Labelled controls start on one edge *(the owner's report of 2026-11-08; Sprint 28 plan amendment D-A5; board `mockups/ux-design-2026-11-08-sprint28/07-basis-and-bar` ④, pick A; issue 1435)*

**The rule, for every page:** a bar of **labelled controls** (a label beside
a segmented control, a select or a chip family) is one component, and
**when its groups wrap onto several rows, every control starts on the same
edge**. A wrapping flex row of `label + control` pairs is never the layout:
it puts each control right after its own label, so controls under one
another sit offset by the difference of their labels (the stacked chart's
bar at 390 px: 66, 118 and 84 px).

- **One line while it fits.** Where every group fits on one line, the bar
  stays one row, as today.
- **A label column when it wraps (A).** Where the groups do not fit, the bar
  becomes a two-column grid: the labels in one column as wide as the
  longest label, the controls in the second, each control at its natural
  width from the column's start. The switch is a container query on the
  bar, not a viewport breakpoint, so the sidebar's width never decides it.
- **Label above as the floor (B).** Where the label column and the widest
  control together do not fit the bar's own width, every label moves above
  its control, all at the bar's left edge. Never a control cut or scrolled
  sideways.
- **The label is the control's label**: `<label for>` for a select,
  `aria-labelledby` for a segmented control's group, as today.

*Why a rule and not a fix:* the defect is a layout habit, not one bar's
CSS; every bar built as a wrapping row of pairs repeats it at some width.
The stacked chart's bar is the component's first user (Sprint 28 S2); the
other bars move to it, and a browser walk at 390 and 1200 px asserts the
shared edge on every page (issue 1435, Sprint 29). Until then, a new bar of
labelled controls is built as this component and its story names the rule.

**The same day, for I1:** the stacked chart's basis broke UX-DR11 as
amended by I1 (#1351; method sentences behind the section ⓘ, the short
basis visible), five sentences open under the chart. Issue 1435 gives
that rule its backstop too: no visible free paragraph past one sentence
outside an ⓘ, a data note or a registered basis line.

### The control bar *(2026-11-12, issue 1435, Sprint 29 L1; board `mockups/ux-design-2026-11-12-sprint29/06-control-bar` and its inventory §2; plan D-6)*

The component is `PortfolixirWeb.ControlBar.bar/1`, CSS `.control-bar*`
between the markers `control-bar begin` and `control-bar end` in
`app.css`. Its anatomy:

- **The bar** (`div.control-bar`) is the container `control-bar`: an
  optional **head** on a line of its own (the stacked chart's breadcrumb),
  then **the controls** (`.control-bar__controls`), one **group** per
  labelled control.
- **A group** (`.control-bar__group`) is its **label**
  (`.control-bar__label`) and **one control element**: a segmented control,
  a select, a chip family or a field (a field with its button, or a chip
  family, is one element around them). A select's or a field's label is a
  `<label for>`; a segmented control's or a chip family's is a `span` whose
  id the control names in `aria-labelledby`. A group may be a form (its id
  and `phx-change`), with the label inside it. A group without a label (a
  checkbox that carries its own) keeps its control in the control column.
- **One line** while every group fits: each label 600, 2 px, then 6 px to
  its control; 8 px between groups.
- **A, the label column**, once the bar is at most its **fold** wide: a
  two-column grid, the labels in a column as wide as the longest label,
  every control from the second column's edge at its own width, 10 px from
  the column, 8 px between rows. A chip family's chips wrap inside the
  control column, never under the label.
- **B, labels above, the floor**, once the bar is at most its **floor**
  wide: one column, every label above its control, both at the bar's left
  edge, 4 px from label to control and 6 px under the control. **B applies
  where the label column and the widest control together do not fit the
  bar's own width**: the stacked chart's bar below 380 px; a bar whose
  control is full width on the phone (the sale comparison's segmented
  control, board 06 ②) at a wider floor. Where the fold and the floor both
  apply, B wins.
- **The fold and the floor are named widths**, each a class on the bar with
  one container query (a container query cannot read a variable): the fold
  560, 760 (the default), 780, 860, 900 or 960 px, or always (a chip row whose
  families never fit one line, board 06 ③ and ④); the floor 330 (the default),
  380 or 560 px, or always. A bar picks the width at which its groups measured no
  longer fit; a new width is one more rule, which sets the layout's
  variables on the controls.
- **Measured in every font** *(PR 2's closing act, board 06 ⑮)*: the app
  shipped no web font, so `--font-sans` drew Inter where it was installed
  and the device's own sans elsewhere; CI's runner drew DejaVu Sans, the
  widest of the common ones, and broke the folds and floors measured in
  Inter alone. Since Sprint 30 F1 (#1221) the app ships Inter, and the
  rule stays: a font file that cannot load draws the fallback
  (`font-display: swap`), so the walks still measure DejaVu Sans, and they
  require the page's own Inter, loaded from its `/fonts/`, instead of an
  installed one (CI's browser job installs only `fonts-dejavu-core`). A
  fold or a floor is at least **16 px above the wider** of the bar's
  widths in Inter and in DejaVu Sans, and `test/browser/control_bar.js`,
  `crash_section_layout.js` and `closing_act_layout.js` measure every bar
  in both (`test/browser/fonts.js`), failing where the page did not load
  its Inter or DejaVu Sans is missing.

A chip family in a group is one control: its chips wrap inside the control
column, and the family's label shares its first chip's baseline, so a
family of several lines keeps its label on its first line.

**The bars on the component** (the inventory's §1; Sprint 29 L1 and L2):

| Bar | File | Fold, floor | Groups |
|---|---|---|---|
| The stacked chart's bar | `live/portfolio/stacked_chart.ex` | 780, 380 (the floor moved from 330 to 340 by PR 2's closing act, whose walk found the German label column and level control needing 334 px, board 06 ⑭; then to 380 and the fold from 760 to 780, measured in both fonts: the German label column 333 px in Inter and 357 px in DejaVu Sans, the German line 704 and 753 px, board 06 ⑮; at a 390 px window, a 358 px bar, the labels stand above; Sprint 30 W1's „Achse“ at *Gesamt* keeps both, `stack_axis_layout` in `test/browser/control_bar.js`) | Ebene, Achse (at *Gesamt* without a filter in *Wert*, I43), Klassifizierung, Sortieren |
| The journal (board 06 ①) | `live/journal_live.ex` | always, 330 | Akteur, Vorgang (chips), Art (select, its label now visible), Seit (field), the scenarios checkbox in the control column; one bar where there were two, the form around it |
| „Nach dem Verkauf“, Vergleich (board 06 ②) | `live/sale_hindsight_section.ex` | 860, 560 (the fold moved from 760 to 840 by L3's walk, which measured the line wrapping the benchmark select under the comparison up to a 793 px bar; then to 860, the English line with a benchmark 798 px in Inter and 834 px in DejaVu Sans, board 06 ⑮) | Vergleich (segmented), „Fester Zins % p. a.“ (field and Anwenden) or the benchmark select (label hidden) in the control column; labels above below 560 px, where the full-width comparison does not fit beside a label column |
| Wertpapiere, the chip row (board 06 ③) | `live/securities_live.ex` | always, 330 | Bestand, Datenqualität (both named now), Währung, Anlageklasse, Geändert seit, „Weitere Filter“ in the control column; the phone's filter sheet unchanged |
| Transaktionen, the chip row (board 06 ④) | `live/transaction_management_live.ex` | always, 330 | Konto, Typ, Geändert seit; the phone's filter sheet unchanged |
| Prognosen, author and model | `live/predictions_live.ex` | always, 330 | Urheber, Modell (when a model is recorded) |
| Allokation, the drift filter | `live/portfolio_live.ex` | always, 330 | „Abweichung ab“, beside „Alles ausklappen“ |
| Risiko, Crashes (Sprint 29 C6, on the component since Lane L's integration) | `live/risk/crash_section.ex` | 900, 330 (the walk measured the line wrapping up to an 877 px bar, the window's select at its 19.5rem cap, 16 px more at its 20.5rem cap since PR 2's closing act; one line at a 1200 px window, a 924 px bar. In DejaVu Sans that line needs 939 px, so on the line the window's group takes the room the line leaves, from 16rem up to its own width: the German line needs 770 px in Inter and 805 px in DejaVu Sans, board 06 ⑮. Since Sprint 30's closing act after CI the select has no fixed cap, only the room it is given: at a 1200 px window 357 px in Inter, where the cap's 328 px cut a short manual window in Playwright 1.65's headless shell, board ux-design-2026-11-15-sprint30/05) | Fenster (select), Liste, Wertpapiere |
| Chart, the cycle bar (Sprint 29 H7, on the component since Lane H's integration) | `components/cycle_chart.ex` | 760, 560 (its German line, „Zyklen“ and „Strecken“ with their controls, measures 569 px in Inter and 584 px in DejaVu Sans; the labels stand above at 560 px and under, as board 07 ⑧ drew them; `test/browser/cycle_chart.js` measures it in both fonts) | Zyklen (segmented), Strecken (the three switches, in „Zeitachse“ only); the health line and „Jetzt lesen“ under the bar, outside it |

The review seed records two predictions, one an agent's with a model, so
the walk reaches Prognosen' bar; the drift filter shows on the seed's plan
once „Daten als Tabelle“ is open; its manual crash window „Synthetic dip“
(step 23) shows the Crashes bar. The cycle bar shows only once „Zyklen“ is switched on
for a security bound to a chain, which no page of the review seed links,
so the walk does not reach it: the static check holds it to the component,
and its own walk, `test/browser/cycle_chart.js`, measures it. „Halving-Kette“
in the edit form is a form's field, registered as such. The crash benchmark's form in the crash
windows' disclosure (board 02 ④) is one labelled select with its buttons
under it, not a bar, and is registered as such in
`test/invariants/control_bar_labelled_controls_test.exs`. `test/browser/control_bar.js` measures
each bar at 390 and 1200 px in German and English.

## Amendment 2026-11-09 — The version at the menu's foot *(Sprint 28 V2, idea I27, FR-55; board `mockups/ux-design-2026-11-08-sprint28/04-version`; plan D-6, D-7; issue 1429)*

**Placement.** The last element of the sidebar (`#sidebar-version`, after
the navigation and after „Abmelden“ when the login is on), pushed to its
foot. On a phone the sidebar is the menu sheet, so the version sits at the
sheet's bottom; the top bar carries nothing new. The collapsed rail leaves
it out: it has no room for a label and a value, and the open sidebar and
the phone's sheet show it.

**Anatomy, top to bottom:**

- **A hairline above** (`border-top: 1px solid var(--color-border)`), inset
  12 px from the sidebar's sides, 10 px above the label.
- **The label** „Version“, small (10.5 px, weight 700, `0.06em` tracking,
  upper case), in the muted text colour.
- **The value** (11.5 px), in monospace (`--font-mono`), muted, by kind:
  - **release** — the calendar tag (`2026.11.12`), a link to its release
    notes on GitHub, titled „Versionshinweise auf GitHub“;
  - **build** — `branch · short hash · date` (`main · 3cba116 ·
    08.11.2026`), the date in the page's language, the branch left out for
    a detached checkout; a link to the commit on GitHub, titled „Commit auf
    GitHub“;
  - **unknown** — „unbekannt“ in italics, in the sans face, and no link.
- A link ends in a small `↗` (aria-hidden, at 70 % opacity) and turns
  accent and underlined on hover; under a coarse pointer its hit area is
  44 px tall without moving its line (the remedy's touch target).

**What it does not do.** The link opens in a new tab with
`rel="noopener noreferrer"`: the operator follows it, and the page loads
nothing from GitHub, so GitHub learns of the instance only when the
operator clicks. The value is never a guess: it is what the code was
compiled from (`Portfolixir.BuildVersion`), and a build without its build
arguments reads „unbekannt“ (plan D-7). The same value answers
`GET /api/v1/version` and `portfolixir.version`. It is no figure, so the
privacy mode leaves it as it is.

<!-- S28 N7 begin -->
## Amendment 2026-11-09 — The page „Nachrichten“ *(Sprint 28 N7, ADR-0056 §10; board `mockups/ux-design-2026-11-08-sprint28/01-news-view`, variant A; plan D-3, D-5)*

The operator's view of the news reads the agent has had since Sprint 27:
what is new, what waits to be assigned, and whether the collector is
alive. Built in `PortfolixirWeb.NewsLive`. **No logic of its own:** each
region reads through the context function the API's read answers from,
with the API's defaults — the health line `Portfolixir.News.health/1`
(`news.health`), the queue `Portfolixir.News.Reads.list/2` with
`assignment` `ambiguous` and `unassigned` (`news.list`), the digest
`Portfolixir.News.Reads.digest/5` (`news.digest`) — so the screen states
what the agent reads for the same request; a LiveView test per region
compares the two (plan D-1, criterion 6).

### Placement and URL

The sidebar's first group, after „Wertpapiere“: `#nav-news`,
„Nachrichten“, its own glyph (`:newspaper`, a folded page with lines; no
other destination carries it), current on `/news` and its tabs; the
phone's menu is the same sidebar. The top bar reads „Nachrichten“ over
„Was die Feeds liefern, wie der Agent es sieht“. Three first-level tabs
(`AppShell.area_tabs/1` with `patch`, `#news-tabs`): „Meldungen“ (`/news`,
the page's glyph), „Feeds“ (`/news?tab=feeds`, `:signal`) and „Quellen“
(`/news?tab=sources`, `:globe`). The tab is the address, so a link handed
over reopens it; a tab the page does not know opens „Meldungen“. The
digest's cut is the API's `since`, read by the API's parser; none, or one
it cannot read, is the API's 24 hours.

### Anatomy, top to bottom

1. **The health line** on every tab (`#news-health`, a wrapping row of
   house badges in the controls band): „3 Feeds“, „1 veraltet“ (warning
   when above 0), „N mit wenig Ertrag“ (warning, only when above 0), „N
   Fehler (heute und gestern)“ (danger when above 0), „N Meldungen in
   24 h“, „heute 2 nicht zugeordnet · 1 mehrdeutig“ (the health's day),
   and „heute N verworfen, davon M aus gesperrten Quellen“ only when
   above 0. Each count is the health read's, summed over its feeds.
2. **„Meldungen“** — two sections:
   - **„Zuzuordnen“** (`#news-queue`), its ⓘ with the matcher's rule and
     what „Zuordnen“ does. The basis line „mehrdeutige zuerst, jeweils
     neueste zuerst · 3 Meldungen · Zeiten in UTC“ („je die neuesten 20“
     when a page is cut, UX-DR26). The table (`#news-queue-table`)
     Meldung · Quelle · Zeit · Zuordnen: the title over its state,
     „mehrdeutig · Kandidaten: A · B“ or „nicht zugeordnet · kein
     Wertpapier des Universums genannt“; the domain with its tier chip;
     the publication to the minute; the picker — a select „— Wertpapier
     wählen —“ with the candidates first („Kandidaten“), then the news
     universe („Weitere Wertpapiere“), and the ghost button „Zuordnen“.
     The write is `Portfolixir.News.assign_item/4`, the one `news.assign`
     calls, journaled under the UI actor; the item leaves the queue and
     the inline result reads „Die Meldung ist ‹Wertpapier› zugeordnet.“
     Submitting without a security writes nothing: „Zuerst ein Wertpapier
     wählen.“ (attention). **No suggestion beside a row:** the board drew a
     label's `suggested_security_id`, but a label is a story's and a queue
     item sits in no story, so the read carries none (N4's contract note).
     Empty: „Nichts zuzuordnen: …“, no table.
   - **„Neu je Wertpapier“** (`#news-digest`), its ⓘ with three sentences
     (read without a consumer, so the page moves no agent's position; what
     counts and what is hidden; a label is machine-made and hides nothing
     certain). The basis line „seit 08.11.2026 10:55 UTC · das
     Nachrichten-Universum · Materialität ab 2 oder von Emittent oder
     Aufsicht · höchstens 12 Zeilen“. The table (`#news-digest-table`)
     Wertpapier · Meldungen · Wichtigste Meldung · Einordnung: the whole
     name linking the security (the read's 20-character name is the
     agent's budget, not a fact), the count, the top story's title (as the
     digest cuts it, at 50) over its tier chip and time, the event types
     and „Materialität 2“ with the chip „maschinell“, or „ohne
     Einordnung“. A category's row (thematic stories) follows with its
     name. Under it, always, what the digest left out (C5): „1 Wertpapier
     ohne Neues · 6 Meldungen aus Aggregatoren oder Themen ausgeblendet
     (ohne Einordnung oder Materialität unter 2)“ and „N weitere Zeilen
     nicht gezeigt“ when cut. Empty: „Seit dem Stichzeitpunkt nichts
     Neues.“
3. **„Feeds“** (`#news-feeds`), its ⓘ with stale, the errors' two server
   days, the yield and its low-yield rule, and that registering stays
   with the API and the agent (plan D-3). The basis line „In der
   Reihenfolge der Anlage · gezählt nach Erstabruf · Zeiten in UTC“. The
   table (`#news-feeds-table`) Feed · Klasse · Bindung · Letzter Abruf ·
   24 h · Fehler · 30 T · übernommen · Ertrag · Zustand: the URL (breaking
   at its line's end, never inside a path) over „letzter Fehler: code“
   when the fetcher recorded one; the class code; the bound security
   (linked), the category, or „Universum“ for an aggregator; the last
   good fetch; the health's `items_24h`, `err_24h`, `items_30d`,
   `promoted_30d`; `yield_30d` as a percentage („0,0 %“, „—“ without
   items); the state chips „pausiert“ (undetermined), „veraltet“ and
   „wenig Ertrag“ (warning), „letzter Abruf fehlgeschlagen“ (danger), or
   „ok“ (neutral). Empty: „Noch ist kein Feed angelegt. …“
4. **„Quellen“** (`#news-sources`), its ⓘ with the unrated default
   (awareness), the blocked drop, and that a rating by hand outlives a
   default. The table (`#news-sources-table`) Domain · Stufe · Gesetzt:
   the domain, its tier chip (primary accent, blocked danger, the others
   neutral), „von Hand“ or „Voreinstellung“. Empty: „Noch ist keine Quelle
   bewertet: …“

Stored foreign text — a title, a domain, a URL, an error code — is shown
with each invisible character spelled `[U+XXXX]` and isolated in `<bdi>`
(ADR-0054 §4, the companion's spelling). Tier and class codes are shown as
the agent reads them, untranslated; an event type reads in words
(`PortfolixirWeb.EventTypeLabel`, S28 N8: „Kapitalmaßnahme“, never
`capital_measure`). **Feeds and sources are shown, not edited** (plan
D-3): neither tab carries a form.

### Under 560 px *(UX-DR27)*

Each table gives way to two-line rows (`ul.phone-rows.news-rows`): a queue
row is the title over its source, tier and time, its state, and the picker
on one line; a digest row the name over the top story and its label, the
count right; a feed row the URL over class · binding · last fetch, the
30-day counts and yield, the state chips, its 24-hour count right over its
errors; a source row the domain over who set it, the tier chip right. The
health line wraps. Nothing scrolls sideways at 390 px.

### The privacy mode

The page shows no amount: counts, a yield in percent, times and names.
The privacy backstop (`privacy_mode_routes_test.exs`) and the browser's
leak walk open `/news` and its two other tabs on a small news world
(`Portfolixir.NewsFixtures.page_world!/1`).

### The `app.css` rules (between `S28 N7 begin` / `end`)

`.news-health` (a wrapping badge row, `--space-2` gaps, `--space-3` block
padding); the tables' fit to their wrappers (`min-width: 0`, top-aligned
cells, a title cell's 14 rem floor wrapping anywhere, headers, times and
counts never wrapping); `.news-title`, `.news-url` (breaks at the line's
end), `.news-sub` (the muted 12 px second line); `.news-label--none`;
`.news-states`; `.news-assign` (the select at 12 to 16 rem beside its
button, on one line); `.news-rows .phone-row` two tracks; the table
wrappers hidden under 560 px. Every colour is a token.

### Stated, not settled here

- ~~**The feeds' URLs and bindings and the rated sources have no API
  read.**~~ Settled in the same sprint (N7's coverage): `GET
  /api/v1/news/registry` (`news.registry`) lists both, and the Feeds and
  Quellen tabs read through the same `Portfolixir.News.registry/1`; the
  Feeds tab's „Bindung“ cell adds the feed's language („· de“).
- **The digest reads the news universe**, not the selected view; `view_id`
  narrows the agent's digest and is not offered here.
- **The queue shows the API's first page of each kind (20)** and says so
  when cut; the rest is reached by assigning, or over the API.
<!-- S28 N7 end -->

<!-- S28 N8 begin -->
## Amendment 2026-11-10 — Wertpapier → Nachrichten: a security's stories and „Ins Research-Log“ *(Sprint 28 N8, ADR-0056 §8, §10; board `mockups/ux-design-2026-11-08-sprint28/01-news-view`, "Am Wertpapier"; plan D-5)*

The security page's eleventh tab, „Nachrichten“ (English "News"), shows
the stories the news layer keeps for one security, as the agent reads
them, and is where the operator keeps one in the research log. Built in
`PortfolixirWeb.Securities.StoriesTab` (its panel and its note form) and
`PortfolixirWeb.EventTypeLabel` (the event types' and tones' words, shared
with the news page and the chart's note markers). **No logic of its
own:** the rows are the page `news.list` answers for the security with
`fields=std` and the API's defaults (`Portfolixir.News.Reads.list/2`), the
line on top `securities.dossier`'s news block
(`Portfolixir.News.dossier_block/2`); a LiveView test compares the rows
with the API's.

### Anatomy

1. **The tab** sits after „Research“ and before „Prognosen“
   (`#detail-tab-news`, `tab=news` in the URL): a story is kept in the
   research log, so the two stand together. Eleven tabs keep the row's
   scroll and roving tabindex. The stories are read only while the tab is
   open.
2. **The line and its ⓘ** (`div.detail-tab-hint`,
   `data-role="stories-basis"`): „Die Meldungen zu diesem Wertpapier, die
   die Nachrichtenschicht hält, neueste zuerst, so wie der Agent sie
   liest.“ The ⓘ: a label is an outside model's reading, marked
   „maschinell“, and moves nothing; what „Ins Research-Log“ pre-fills and
   that only saving writes; only an entry with a headline is drawn on the
   chart, a story never.
3. **The week** (`.news-health`, `data-role="stories-week"`): the chips
   „7 Tage: 6 Meldungen · 2 primär“ and „höchste Materialität 2“ (only
   with a labelled story), the dossier block's `count_7d`, `primary_7d`
   and `max_materiality`.
4. **The table** (`#security-stories-table`, `.news-table`) Meldung ·
   Quelle · Zeit · Einordnung · (action), one `tr[data-story]` per story in
   the read's order: the title (spelled, `<bdi>`) over „3 Quellen zur
   selben Meldung“ when it has several; the representative's domain (the
   std row's `domain`, cut at 40 as the companion spells it) with its tier
   chip (primary accent, the others neutral); the publication to the
   minute in UTC; the label — the event type in words, „Materialität 2“
   and the chip „maschinell“ — or „ohne Einordnung“; the ghost button „Ins
   Research-Log“, or the neutral chip „übernommen“ (its notes' ids in the
   title) for a story with notes. Tone is not in the row: `news.list` does
   not answer it (ADR-0056 §7). „Die neuesten 20 Meldungen; den Rest liest
   der Agent mit dem Cursor.“ when the page is cut. Empty: „Zu diesem
   Wertpapier ist noch keine Meldung eingegangen. …“
5. **The note form** (`#story-promotion-form`, the research form's
   anatomy in a bordered elevated panel above the table), opened by „Ins
   Research-Log“ and closed by „Abbrechen“ or a save; a click on another
   tab or security closes it. Its head „Ins Research-Log“ and the hint
   „Aus der Meldung „…“: Erst das Speichern des Eintrags schreibt etwas.“
   The fields are what the agent may change beside a `cluster_id`: Art
   („Beleg“ or „Ereignisergebnis“), Ereignisart (the eight in words, or
   „— nicht angegeben —“), Tonalität („positiv“, „neutral“, „negativ“,
   or none), Überschrift (full width), Eintrag (the body, required). Under
   them the story's facts, shown and not offered (`dl.research-entry__facts`):
   Stichtag, Quellenqualität and Quellenlink, with „Datum, Quellenlink und
   Quellenqualität stammen aus der Meldung.“ The primary button „Ins
   Research-Log speichern“ beside the ghost „Abbrechen“.
   - **Pre-filled as the agent's write pre-fills** (ADR-0044's amendment,
     A2): the proposal is `Portfolixir.News.story_proposal/2`, the very
     pre-fill `notes.append` with `cluster_id` writes — the headline cut at
     80 on a word boundary as the companion spells it, the active label's
     event type and tone, the representative's day, the best-tier link,
     §3's source quality. **Opening writes nothing (NFR-10).**
   - **The save is the agent's write**
     (`Portfolixir.News.append_note_from_story/3`, under the UI actor, the
     author the operator). A field left as proposed is not sent, so the
     server fills it as it would for the agent and the entry keeps the
     label's id; a field changed is sent, an emptied one as `null`. The
     story's members turn `promoted`, the row reads „übernommen“, the
     research log reloads, and the result reads „Eintrag #N ins
     Research-Log übernommen.“
   - **A refusal stays in the form:** the headline's or the body's error
     under its field (`.field-error`, `aria-invalid` on the input), any
     other in the form's error list; what was typed stays. A title that
     carries an invisible character makes the proposed headline invalid
     (N5's finding): the error names it, the house note (`AppShell.invisible_text_note`)
     spells it, „Die Überschrift muss neu geschrieben werden: Der Eintrag
     lehnt unsichtbare Zeichen ab.“, and an edited headline saves.

### Under 560 px *(UX-DR27)*

The table gives way to `ul#security-stories-phone-rows.phone-rows.news-rows`:
the title over its domain, tier and time, the label, then the button or
„übernommen“. The form's grid falls to one column, its actions wrap.

### The privacy mode

The tab shows no amount: titles, domains, times, counts and labels. The
privacy backstop opens `/securities/:id?tab=news` on its news world, and
the browser's leak walk presses the tab on the most traded security, where
`NewsFixtures.page_world!/1` puts its story.

### The `app.css` rules (between `S28 N8 begin` / `end`)

`.story-promotion-form` (a `--space-3` padded panel, `--color-border-strong`
border, `--radius-md`, `--color-bg-elevated`), its `h3` at 15 px,
`.field-error` without its margin inside it, the source link breaking
anywhere, `.story-promotion-form__actions` (a wrapping row, `--space-2`).
Every colour is a token; the table and phone rows are N7's.
<!-- S28 N8 end -->

<!-- S28 N9 begin -->
## Amendment 2026-11-10 — The security chart's note pins *(Sprint 28 N9, ADR-0056 A2, ADR-0044's amendment of 2026-11-06; board `mockups/ux-design-2026-11-08-sprint28/01-news-view`, marker A; plan D-5)*

What lasts from news is a research note with a headline, an event type
and a tone, and the security chart draws exactly that: **research entries
with a headline, never a story or a raw item** (A2). Built in
`PortfolixirWeb.Components.SecurityChart` (attributes `notes` and
`show_notes?`; off by default, so no other chart draws pins) and fed by
`SecuritiesLive`'s `chart_notes/1` from the research log the pane already
holds.

### Anatomy

1. **One pin per day** with notes in the chart's window
   (`g.note-pin[data-date]`): a head (`circle.note-pin__head`, r 6.5 view
   units) at the plot's top edge, 7.5 units under it, over a dashed stem
   (`line.note-pin__stem`, 1.2 wide, dashes 2/3) down to the day's close
   (the last on or before it). The head sits above every price, so it
   never covers a trade's ▲/▼ on the line (marker B, dots on the line, did:
   plan D-5); the pins draw after the trades and before the axis labels.
2. **The tone** is the head's colour and its glyph (UX-DR7, never colour
   alone): +1 `--color-positive` with a plus (`path.note-pin__glyph`,
   `note-pin--pos`), −1 `--color-danger` with a minus (`note-pin--neg`), 0
   or none `--color-text-muted` without a glyph (`note-pin--neu`); the
   stem takes the head's colour; the glyph and the halo are `--color-bg`,
   as the trades' halo is. Tone is a stored reading, never a signal: it
   colours and nothing else (ADR-0044's amendment).
3. **Several notes on one day are one pin** (decided here): two heads on
   one x would hide each other. Its tone is theirs when they agree, else
   `note-pin--mixed` (muted, no glyph); its count stands beside the head
   (`text.note-pin__count`, 10 CSS px at every width, `--chart-upx`).
4. **The tooltip:** the crosshair's tooltip (`ChartCrosshair`) adds, under
   the date and price (and a trade's line), each note of a pin within half
   a day of the pointer's point — its headline (`.chart-tooltip__note`,
   sans, 600, wrapping at 260 px) over „Kapitalmaßnahme · positiv ·
   08.11.2026“ (`.chart-tooltip__note-meta`, the event type and the tone
   in words, `PortfolixirWeb.EventTypeLabel`, then the date, each part only
   when stated). The pin's `<title>` carries the same lines. Every string
   is the server's, in the page's language, written as text.
5. **What is drawn:** an entry with a headline (only `evidence` and
   `event_result` carry one) whose `as_of` lies in the window, and that no
   later entry supersedes — a pin cannot say it was replaced or
   retracted, and the log shows it marked. A note kept from the tab
   „Nachrichten“ is drawn at its story's day once saved, and not before.
6. **The toggle:** „Notizen anzeigen“ (`#toggle-notes`, a `.chart-toggle`
   pressed by default) right after „Transaktionen anzeigen“ on the
   Diagramm tab; the Übersicht's small chart has no toolbar, so its one
   toggle (`#toggle-notes-overview`) stands under it, only when the
   security has a note to draw. Both switch one setting of the pane.

### The privacy mode

The pins stay: a headline, an event type, a tone and a date name no
amount (board 01). The chart's axis turns to percent as before; the stem
still ends on the line. The privacy backstop opens the Diagramm tab and
the Übersicht with a kept note's pin, and again with „Notizen“ off; the
browser's leak walk opens the same four states (the tab's note form
included) in both themes at both widths.

### The `app.css` rules (between `S28 N9 begin` / `end`)

`.note-pin__stem`, `.note-pin__head`, the `--pos` and `--neg` heads and
stems, `.note-pin__glyph`, `.note-pin__count`, `.chart-tooltip__note` and
`__note-meta`, `.overview-chart__toggles`. Every colour is a token.
<!-- S28 N9 end -->

<!-- S29 N3 begin -->
## Amendment 2026-11-12 — A research entry reads what the agent reads *(Sprint 29 N3, the Sprint 28 close-out's two-way coverage finding; ADR-0056 D6, D8, E2; ADR-0044's amendment of 2026-11-06; board `mockups/ux-design-2026-11-12-sprint29/03-research-entry`, variant A; plan D-6)*

The four columns D6 added to an entry (`headline`, `event_type`, `tone`,
`news_label_id`) were written by the agent and drawn as chart pins, and
the Research tab showed none of them. The entry now opens with the pin's
two lines: **the headline behind the pin's glyph, „Ereignisart ·
Tonalität“ in words under it**. Variant B (the event type as a third badge
in the head, the tone only as the glyph) would have read differently from
the tooltip and stated the tone by colour and shape alone; C (a filter by
event type) waits until a security has dozens of entries and would need
`event_type` on `GET …/notes` and `notes.list` first.

### Anatomy, top to bottom *(inside `li.research-entry`)*

1. **The head** (`.research-entry__head`: kind badge, source-quality
   badge, „#id · as of · author“), unchanged; then **the markers**
   („Ersetzt #n“, „Ersetzt durch #n“, „Widerruft #n“), unchanged.
2. **The headline** (`p.research-entry__headline`, only when the entry has
   one): a flex row, the glyph first (`svg.note-glyph`, 14 px, `flex:
   none`, 2.5 px down so its middle sits on the first line), the headline
   in a `span` (14.5 px, 650, line height 1.35, `overflow-wrap: anywhere`).
   The glyph is `SecurityChart.note_glyph/1`: the pin's head (r 6, a halo
   of `--color-bg-elevated`) and the pin's own glyph path for the tone
   (`note-glyph--pos` a plus on `--color-positive`, `--neg` a minus on
   `--color-danger`, `--neu` none on `--color-text-muted`, for 0 and for no
   tone). It is `aria-hidden`: the tone stands in words on the next line
   (UX-DR7).
3. **The label** (`p.research-entry__label`, 12 px, `--color-text-muted`,
   a wrapping flex row with a 6 px gap), only when one of its parts is
   there:
   - „Zahlen · positiv“, `EventTypeLabel.line/2` — the function the pin's
     tooltip reads its second line from, before the date; each part only
     when stated;
   - „maschinell“ (`.badge.badge--neutral`, the news views' badge, title
     „Ereignisart und Tonalität aus der Einordnung eines Modells
     übernommen; mit dem Schreiben bestätigt“) **only where
     `news_label_id` is set**. `machine_generated` stays reserved for a
     local model (ADR-0044) and keeps its words in the head's meta line,
     „maschinell erzeugter Vorschlag“;
   - „nicht im Diagramm, weil ersetzt“, after a „·“ when a part precedes
     it, on an entry with a headline that a later entry supersedes — the entries `chart_notes/1` leaves out, by
     the same test (ADR-0056 D8: a pin cannot say it was replaced).
4. **The body**, the invisible-text note and **the facts**, unchanged but
   for **the source link**: its text is the link's host, lower-cased
   („ir.example“), its `href` the full link, `target="_blank"`,
   `rel="noopener noreferrer"`; a link without a host reads „Link“. The
   link is printed in full nowhere on the tab (ADR-0056 E2), and has no
   `title` that would print it.

An entry without a headline, an event type, a tone and a news label (an
older one, or a thesis, a risk, a decision) draws neither line and looks
as before.

### At 390 px *(board ④)*

The headline wraps beside the glyph, which stays on its first line; the
label wraps as one line under it: the „·“ before „nicht im Diagramm,
weil ersetzt“ ends the part before it, joined by a no-break space, so no
line starts with it (closing act, D3). The browser walk
`research_entry_phone.js` measures both at 390 px, with an 80-character
headline and a 400-character link, and that nothing runs past the entry,
and a superseded entry's label, which wraps, for a line starting with
„·“.

### The privacy mode

The lines stay: a headline, an event type, a tone, „maschinell“ and the
superseded note name no amount (ADR-0056 D8, as the pins).

### The `app.css` rules (between `S29 N3 begin` / `end`)

`.research-entry__headline` and its `span`, `.research-entry__label`,
`.research-entry--superseded .research-entry__headline` (600),
`.note-glyph` with its `circle`, `--pos`, `--neg` and `path`, and
`.research-entry--superseded .note-glyph circle` (`--color-border-strong`,
as the superseded entry's left edge). Every colour is a token.
<!-- S29 N3 end -->

<!-- S29 N4 begin -->
### The form that writes them *(Sprint 29 N4; board 03, frames ⑦ to ⑪, A)*

„Eintrag anhängen“ (`#research-entry-form`) writes the three fields the
entry's anatomy above reads, with `notes.append`'s validation
(`SecurityNote.changeset/3`); the author stays the operator and
`news_label_id` stays empty (no label was taken from).

- **Only on the kinds that carry them** (`SecurityNote.marker_kinds()`:
  Beleg, Ereignisergebnis). Any other kind renders none of them, by the
  same `phx-change` that shows the thesis fields on a thesis; a field not
  rendered is not submitted.
- **In the grid, no disclosure**, after Art · Quellenqualität · Stichtag ·
  Ersetzt and before „Eintrag“, in the entry's order: a
  `div.research-entry-form__full.research-entry-form__grid`
  (`data-role="research-marker-fields"`) holding the headline across the
  width (`input type="text"`, `aria-describedby` its hint), the hint
  („Höchstens 80 Zeichen, eine Zeile. Nur ein Eintrag mit Überschrift steht
  als Nadel im Diagramm.“, `p.hint`), then „Ereignisart“ and „Tonalität“
  side by side, each with „— nicht angegeben —“ first and the words of
  `EventTypeLabel`. The controls are those of „Ins Research-Log“.
- **No `maxlength` and no counter**: the browser counts UTF-16 units, the
  server code points, and a paste cut silently would be worse than the
  refusal; the hint names the bound.
- **Refused** like every refusal of the form: „Überschrift: darf höchstens
  80 Zeichen lang sein“ in `.research-entry-form__errors`, the field
  `aria-invalid="true"`, every value kept. The comment „Research-Formular
  B“ would move the three behind a disclosure „Überschrift und
  Einordnung“.

**The `app.css` rule** (between `S29 N4 begin` / `end`):
`.research-entry-form__grid [aria-invalid="true"]` sets
`--color-danger` as the border. Without it the grid's own border rule
outranked the general `[aria-invalid="true"]`, and a refused field kept
its grey border here and in „Ins Research-Log“.

**„Ins Research-Log“ shows its source link as its domain** (ADR-0056 E2),
as the entry does: `PortfolixirWeb.LinkDomain.of/1` is the one helper.
<!-- S29 N4 end -->

<!-- S29 B2 begin -->
## Amendment 2026-11-12 — The benchmark pickers: „Benchmarks“, then „Im Bestand“ *(Sprint 29 B2, issue 1416; ADR-0046's amendment of 2026-11-07, point 3; ADR-0058 F5; board `mockups/ux-design-2026-11-12-sprint29/02-benchmark-picker` ① and ③, pick Q1 A; plan D-5)*

Both screen pickers of a benchmark offer the same two labelled groups, from
one read (`PortfolixirWeb.BenchmarkChoices` over
`Portfolixir.Catalog.BenchmarkSecurity.choices/0`): **„Benchmarks“**, the
securities flagged `is_benchmark`, then **„Im Bestand“** (English "In
holdings"), the unflagged securities held today in any depot — each group
by name, and only securities with a stored quote, so everything offered is
what the API's rule (`BenchmarkSecurity.resolve/1`) accepts. A flagged
security that is also held appears once, under „Benchmarks“. No search
(flip: „Benchmark-Suche“); the held group is the instance's, not the
view's (flip: „Im Bestand je Ansicht“).

- **Vermögen → Bestände, „Benchmark…“** (`portfolio_live.ex`): inside the
  disclosure's form, `div.bm-groups` (`data-role="benchmark-groups"`), a
  grid of a label column (`span.bm-groups__label`, 12.5 px, semibold,
  muted ink) and the options from one edge (`span.bm-groups__options`,
  `role="group"`, `aria-labelledby` its label, `data-group` `flagged`,
  `held` or `other`; the existing `label.benchmark-form__option`
  checkboxes, wrapping). The block takes the form's full width, so the
  rate field, „Anwenden“ and the hint follow on the next line. Under
  560 px the label stands above its options.
- **„Nach dem Verkauf“, the select** (`sale_hindsight_section.ex`): the
  same groups as `<optgroup label=…>` of the native select. Its default
  stays the first flagged security; without one the chooser opens on
  „Ohne“ as before, and „Wertpapier“ then compares with the first held one.
- **„Weitere“** (English "Other"), a third group in either picker, only
  while the address names a security the rule accepts and neither group
  offers (an unheld one with a quote, as an agent's link may carry): it
  is chosen, as the API takes it, and shown ticked or selected there, so
  the picker never shows one security while another is compared, and
  „Anwenden“ keeps it. The board does not draw this state; it is the
  smallest one that keeps the picker truthful.
- A held security named in the address is chosen and compared, never
  dropped to "not selected" or to the default (ADR-0058 F5).

**The `app.css` rules** (between `Sprint 29 B2 begin` / `end`):
`.bm-groups`, `.bm-groups__label`, `.bm-groups__options` and the 560 px
rule. Every colour is a token.
<!-- S29 B2 end -->

<!-- S29 C6 begin -->
## Amendment 2026-11-12 — Vermögen → Risiko: the Crashes section *(Sprint 29 C6, FR-54, issue 1421; ADR-0058 §9 and its amendment's F1 to F4; board `mockups/ux-design-2026-11-12-sprint29/01-crash-section`, and board 02 ④ for the crash benchmark, picks P1 A, P2 A, P3, P4, P5 A, Q2 A; plan D-5)*

`PortfolixirWeb.Risk.CrashSection`, a LiveComponent of the Risk page.
Every list it shows is `Portfolixir.Crashes.rankings/3` over `view:<id>`
or `catalogue`, the call `GET /api/v1/crashes/:key/rankings` makes, so the
screen and the API answer alike for the same window, list and universe.

### Placement and URL

- **After „Kennzahlen des Portfolios“** (P1 A; flip „Crashes ans Ende“),
  whose „Max. Rückgang“ is the same notion on the view, and before the
  concentration sections.
- **The choice is in the address** (P4): `crash` (the window's key,
  `d:<benchmark>:<start>` or `m:<id>`), `crash_list` (`losers`, `winners`,
  `rebounders`) and `crash_universe` (`depot`, `catalogue`), after the
  page's own pairs. Without them the section opens on the **newest
  window**, **Verlierer** and **„Im Depot“** (P3; the API's default stays
  the catalogue). A value the section does not know opens the default.
- **With no view chosen** (Everything) „Im Depot“ lists the securities held
  today in any depot, the API's universe `held` (the closing act; ADR-0058,
  amendment of 2026-11-12, part 2, G2); with a view, `view:<id>`.

### Anatomy, top to bottom *(inside `section#risk-crashes.crash-section`)*

1. **The heading** „Crashes“ with the section ⓘ: the rule (10 %, the
   latest high, the earliest low), the currencies (detected in the
   benchmark's, listed in EUR), the close lookup (7 days, no answer never a
   zero), the rebound span and its calendar days, the ties, and „Kein
   Urteil“.
2. **The no-benchmark note** (UX-DR17 `:note`,
   `data-role="crash-no-benchmark"`) while no crash benchmark is chosen or
   it is no longer available, with „Crash-Benchmark wählen“, which opens
   the disclosure on the benchmark form.
3. **The bar** (`div.control-bar.crash-bar`), DESIGN.md's "Labelled
   controls start on one edge" as the shared
   `PortfolixirWeb.ControlBar.bar/1` of issue 1435 (fold 900, floor 330):
   **Fenster**, a native select (P2 A; flip „Crash-Fenster als Chips“) whose
   options read „Name · TT.MM.JJJJ–TT.MM.JJJJ“, „Ohne Namen · seit … ·
   läuft“ for the ongoing window, and „· manuell“ after a manual one, newest
   first; then **Liste** (Verlierer · Gewinner · Erholer) and
   **Wertpapiere** (Im Depot · Ganzer Katalog) as segmented controls of
   patch links.
4. **The window line** (`p.crash-window`): the name (or „Ohne Namen“,
   italic), the kind badge (`erkannt` neutral; `manuell` in the accent,
   `.crash-badge--manual`, because a person chose its dates), „Hoch
   ‹date› → Tief ‹date›“ (an ongoing window: „Tief bisher“ with
   „vorläufig“), the crash benchmark's fall in its own currency, „erholt am
   …“ or „läuft“; for the rebounders „Erholung gemessen bis ‹date›“ with
   „(Tief + 3 Monate)“ or „vorläufig · vollständig am …“. At its end
   **„Im Depot ansehen →“**, Holdings at `/portfolio?from=<start>&to=<low>`
   (the address's `view` first where it names one, Sprint 30 W2)
   (to today while the window runs), or, for a window that ends before the
   view's first booking, no link and one line: „Die Ansicht beginnt am …:
   in diesem Fenster gab es kein Depot.“ (F4).
5. **The ongoing hint** (`p.hint.crash-provisional`) while the window
   runs: the low and the lists move while the benchmark falls.
6. **The list** (`table.data-table.crash-table`, `is-rebound` for the
   rebounders): #, Wertpapier (in the catalogue a held security carries a
   neutral „im Depot“ badge, the API's `held`), the bar column (44 %, 34 %
   for the rebounders) with a zero line, the entry's bar (loss coral, gain
   teal) and the **crash benchmark's dashed line** at its figure, the
   figure in percent, „ggü. ‹benchmark›“ in points (absent without a
   reference, F2), and for the rebounders „Tage bis Vorkrisenkurs“ (calendar
   days, F3) or „noch nicht“ in the loss colour. The axis below the bars in
   whole percent, rounded outward to a step of at most four intervals,
   zero always inside. Eight entries. A long name and the „ggü.“ head wrap,
   so every column stays in the section; same-named securities carry the
   identifier that tells them apart (`SecurityNames.put_twin_ids/2`).
7. **The basis line** (`p.summary-basis.crash-basis`): the figure and its
   dates, the reference („gestrichelt: Crash-Benchmark, dieselben Tage
   (…)“, for the rebounders „gestrichelt: Crash-Benchmark (…)“, or „kein
   Vergleich: Crash-Benchmark ohne Kurs“, „kein Vergleich: kein
   Crash-Benchmark gewählt“), survivorship („nur Wertpapiere im
   Katalog.“). *Amended 2026-11-19 (Sprint 30 closing act, design critic,
   finding 5; board `ux-design-2026-11-15-sprint30/06` ③):* one sentence
   of at most 25 words in every list, reference and language, the open
   prose rule's, with no exception of its own: the line names the crash
   benchmark by its role, its stored name standing in the „ggü. ‹name›“
   head and the windows' rule line; that a comparison needs the
   benchmark's price or exchange rate on those days is a line of the
   section's ⓘ. The figures: „Grundlage: Kursrendite in EUR, Hoch bis Tief
   des Fensters“, „Grundlage: Anstieg in EUR vom eigenen Tief bis zum Ende
   der Erholungsspanne“, while the span is open „… bis zum letzten Schluss
   (‹Datum›), Spanne offen“. The API's `computation_basis` is untouched.
   *Amended 2026-11-20 (Sprint 30 closing act, UAT persona, finding 5):*
   the last part names the securities the list reads, the universe the
   API's `computation_basis` names: „nur Wertpapiere im Katalog.“ under
   „Ganzer Katalog“ (and on Risk without a portfolio), „nur heute
   gehaltene Wertpapiere.“ under „Im Depot“ at „Alles“, „nur heute
   gehaltene Wertpapiere der Ansicht.“ under „Im Depot“ in a view; at most
   six words, so every case stays within the 25.
8. **The answered and unanswered** (`p.crash-unanswered`): „8 von 214
   Wertpapieren mit Antwort gezeigt · 31 ohne Antwort: …“ per reason, and
   „anzeigen“, which names each unanswered security with its reason.
9. **The windows' disclosure** (`details#crash-windows`, `DisclosureState`,
   open while a form is): „Crash-Fenster · 6 erkannt · 1 manuell · 2 Namen
   ohne Fenster“ (empty parts left out); inside, the rule line with the
   crash benchmark, **„Ändern“** and „Fenster anlegen“; the **benchmark
   form** (board 02 ④, Q2 A; flip „Einstellungsseite“): one select with the
   pickers' optgroups „Benchmarks“, „Im Bestand“ (and „Weitere“ for a
   chosen one neither offers, `PortfolixirWeb.BenchmarkChoices`),
   „Speichern“ and „Abbrechen“ — with none chosen the select opens on a
   disabled „— wählen —“, and a save without a security is refused in the
   form (board 02 ④ A) —, and the hints that every agent reads the
   same windows and that names stay with their benchmark; the **windows
   table** (Name, Hoch, Tief, Rückgang, Erholt, Lücke in days, Art, and
   Benennen / Umbenennen / Name löschen for a detected window, Bearbeiten /
   Löschen for a manual one; the ongoing row on the warning tint; the table
   fits the section and a long name wraps, so the actions stay in it); the
   **name / manual form** (`form.crash-edit-form`: Name, and Hoch and Tief
   as ISO text inputs for a manual window); **„Namen ohne Fenster (n)“**,
   one table per reason under its own sentence (Sprint 30 W2, board
   `ux-design-2026-11-15-sprint30/02` ⑦): the closes changed, with the hint
   that a name is never re-attached by a guess, or hidden because another
   crash benchmark (or none) is chosen, returning with it; each name with
   the benchmark it was given for, „Als manuelles Fenster anlegen …“ (F1: the form
   shows the stored high read-only and asks for the low, required) and
   „Löschen“. Every delete asks first (`data-confirm`).
10. **No window at all**: the note (if no benchmark) and „Noch kein
    Fenster.“ with „Fenster anlegen“.

### Under 560 px of the section *(P5 A; flip „Crashes am Handy als Tabelle“)*

A container query on the section: the bar's controls stand in its label
column (the `stack-bar` rule A); each entry becomes **two lines** — rank,
name (ellipsis) and figure; then the bar under the name and the points
under the figure — and the rebounders' days a third line with their label;
the column heads leave the layout (kept for screen readers); the axis
stays under the bars, and the zero and dashed lines stay on the bar's
line, never across the name above it. The window's select is as wide as
its longest option, up to the room it is given: the section's width here,
the control column in the label column, and on the one line the room the
line leaves, which the window's group takes from 16rem up to its own width
(board 06 ⑮), so the line breaks on the group's 16rem, never on the
select. In a font wider than Inter, such as DejaVu Sans, a 1200 px window
cuts a short manual window's name in the closed select instead of
wrapping the bar onto two edges. Until Sprint 30's closing act after CI
(board `mockups/ux-design-2026-11-15-sprint30/05`) the select was capped at
20.5rem (19.5rem until PR 2's closing act, board 06 ⑫); the 328 px left
„Synthetic dip · 15.08.2022–29.08.2022 · manuell“ 3 px, and Playwright
1.65's headless shell (Chromium revision 1254), which lays the app's Inter
out in whole-pixel advances, needs 332 px for it; at a 1200 px window the
select now has 357 px. „Im Depot ansehen“ joins the line's flow.

### The privacy mode

Nothing changes (plan D-5): the section holds percentages, points, dates
and day counts only, each formatted by a percent or `plain_*` form. „Im
Depot ansehen“ opens Holdings, which hides its amounts there.

### The `app.css` rules (between `S29 C6 begin` / `end`)

`.crash-section` (the container), `.crash-bar select`, `.crash-window`,
`__link`, `__nolink`, `.crash-badge--manual`, `.crash-table` and its
columns, `.crash-track` with `__bar`, `__zero`, `__ref`, `.crash-axis`,
`.crash-unanswered`, `.crash-windows__body`, `.crash-rule`,
`.crash-windows-table`, `.crash-unmatched`, `.crash-edit-form`,
`.crash-form__errors`, `.crash-benchmark-form`, and the 560 px container
rule.
Every colour is a token.
<!-- S29 C6 end -->

<!-- S29 H7 begin -->
## Amendment 2026-11-13 — The halving cycles on the security chart *(Sprint 29 H7, FR-58; ADR-0060 §4 to §7, §11, §12; ADR-0059 §8; idea boards `mockups/ux-design-2026-11-10-idea-i12/01` to `03` as adopted; board `mockups/ux-design-2026-11-12-sprint29/07`, D-6 Q3 to Q9)*

A security bound to a halving chain with at least two confirmed halvings
has the cycle view (ADR-0060 §1), and its Diagramm tab draws it from the
cycles read (`Portfolixir.Catalog.SecurityCycles.for_security/2`, the read
`GET /api/v1/securities/:id/cycles` answers from) and nothing else. Built
in `PortfolixirWeb.Components.CycleChart` (`bar/1`, `health/1`,
`timeline_back/1`, `timeline_front/1`, `aligned/1`, `intervals/1`,
`bands/1`) and `SecurityChart`'s `cycles` attribute; `SecuritiesLive`
holds the toggle, the mode and the three switches.

### Anatomy, top to bottom

1. **The toggle „Zyklen“** (`#toggle-cycles`, a `.chart-toggle`, off by
   default) after „MA200“ in the chart's toolbar, **only where the view
   exists**: not for a security bound to no chain, and not for one with
   fewer than two confirmed halvings (Q3 A; the edit form says why, H8).
2. **The cycle bar** (`.cycle-bar`, under the toolbar while „Zyklen“ is
   on; its labelled controls on the shared control bar since Lane H's
   integration, fold 760, floor 560): the label „Zyklen“ with the segmented control „Zeitachse“ |
   „Ausgerichtet“ (`#cycle-mode-*`); in „Zeitachse“ the label „Strecken“
   with three `.chart-toggle` switches, „Top ↔ Tief“ (on), „Top – Top“ and
   „Tief – Tief“ (`#cycle-line-*`); under them, on its own line, **the
   health line** (`.cycle-health[data-status]`, a dot and a sentence):
   - `by_hand` — „Halvings von Hand · keine Kettenquelle für Litecoin“
     (hollow dot);
   - `current` — „Kettenquelle: mempool.space · gelesen vor 2 Std.“, the
     fallback named „blockstream.info (Ersatz)“ (gain-hued dot);
   - `failed` — the same with „· letzter Versuch fehlgeschlagen: …“, each
     code in words where board 07 names one (`wrong_chain` „falsche Kette:
     Genesis-Block passt nicht“, `tip_behind` „Quelle hinkt hinterher“);
   - `stale` — ADR-0059 §8's sentence „Kettenquelle seit ‹n› Std. ohne
     Antwort · zuletzt ‹Host›, ‹Zeit› · Halving-Schätzung von dann“
     (warning dot, text in the body colour);
   - `refused` — „Eigene Kettenquelle abgelehnt: ‹Host› löst auf eine
     private Adresse auf · nichts gelesen seit ‹Datum›“, the reason in the
     line (Q4 A; danger dot);
   - `never_read` — „Kettenquelle: noch nicht gelesen“.
   „Jetzt lesen“ (Q5) joins the line with H8.
3. **„Zeitachse“** on the price chart, in the chart's own log or percent
   transform, clipped to the plot:
   - behind the line: each confirmed halving a vertical line in the
     warning hue (`line.cycle-halving`), the next one dashed
     (`.is-estimate`) when it lies on the axis; **one band per event**
     (`rect.cycle-band`, neutral, 16 % fill) with „beide Wege“, `agree`,
     darker inside it (`.cycle-band__agree`); the band an outline
     (`.is-outline`, dashed) where a cone goes into it, a dashed edge
     (`.is-single`) for `one_price_relation`, and for `parts_disjoint` the
     outlined hull with its parts filled inside (`.cycle-band__part`, Q7
     A); the **cones** (`g.cycle-cone[data-line]`) from the last anchor to
     the near corners of their own part, two dashed edges, the area at
     10 %, the part at 18 % — „Top ↔ Tief“ neutral, „Top – Top“ the gain
     hue, „Tief – Tief“ the loss hue (board 03);
   - in front of the line: the **segments** (`line.cycle-segment`) of each
     switched-on line, never past the last anchor, each with „‹Tage› T ·
     −87,5 %“ or „· ×2,5“ at its middle; **▲ over each top** (pointing at
     its close, gain hue; the open window's anchored top at 55 %,
     „verankert · vorläufig“) and **▼ under each low** (loss hue; the open
     window's low so far hollow, „bisher … · vorläufig“; a partial window's
     „Tief des Teilzyklus“), each labelled „‹Kurs› · ‹Monat›“; the
     halvings' labels „Halving ‹Datum›“ at the top edge; each band's label
     beside it: „Tief-Band ‹von›–‹bis› USD“, its dates, „beide Wege ‹von›–‹bis›“
     or why not, and its state.
   - Labels are 9 CSS px at every width (`--chart-upx`) over a halo in the
     frame's colour, as the axis labels are. **Under 560 px** only the
     marks, bands, cones and each band's first line stay: a 390 px plot is
     about 130 px tall, and the figures stand in the tables below.
4. **„Ausgerichtet“** (`[data-role=cycle-aligned]`) replaces the price
   chart: the windows laid over each other from their halving, x the
   calendar days („Tag 0“ … every 365), y the close ÷ the halving day's
   close on a log scale with power-of-two ticks („×0,25“, „×1“, „×4“) and
   ×1 dashed; past windows in the gain, loss and muted hues, the open one
   in the accent and wider, a partial one dashed; tops and lows as above
   with „Top Tag 526“; the next low's band in the open window's days; a
   legend of the windows by halving year („(laufend)“, „(Teil)“) and the
   basis line.
5. **The count line** (`[data-role=cycle-count]`): „Zyklen: 3 vollständig,
   0 unvollständig, 1 offen · Kurse ab 01.2013“ (§12).
6. **The interval table** (`table[data-role=cycle-intervals]` in a
   `.data-table-wrapper`, UX-DR15): a column per window by its halving
   year (the partial one badged „Teil“, the open one „offen“), a row per
   relation (Halving → Top, Top → Tief, Tief → Top, Top → Top, Tief → Tief,
   Tief → nächstes Halving), each cell its days and change or factor with
   „Teil“ and „vorläufig“ badges (Q9), then „n = ‹n›“ and the marks
   („1 vorläufig · 1 aus dem Teilzyklus“).
7. **The disclosure „Bänder und ihre Teile“** (`details[data-role=
   cycle-bands]`, closed; Q8): the sentence that the band is no forecast,
   then per event „Hülle der Teile“ with its window, price, where the ways
   agree (or „ein Kursweg, kein „beide Wege““ / „Wege uneinig“ with the
   reason's code) and its state; under it each part: „ab Top 10.2025 ·
   Zeit n = 2, Kurs n = 2“ (a borrowed price side „Kurs aus Top → Top“, a
   fallback rule named), badges, window, price and state, or why it is
   absent („wartet, bis das Tief des laufenden Zyklus endgültig ist“).
   **The states** read „offen“, „läuft“, „erreicht“, „verfehlt“, with „·
   Fenster vorbei“ once the window has ended (Q6).

### The privacy mode

A price is an amount. The price chart keeps its percent axis (as today);
a top's or a low's label names its month only, a band's label its kind,
dates, „beide Wege“ and state, no price; the disclosure's prices are the
mask (`Format.decimal/3`). Days, changes, factors, counts, dates and
„Ausgerichtet“'s index axis are no amounts and stay. The browser walk
(`test/browser/cycle_chart_test.exs`) checks both themes at 1200 and
390 px and the privacy mode at both widths: no sideways scroll, the bar's
labels over their controls at 390 px, every shown label at least 7 px,
no price in the privacy mode.

### The `app.css` rules (between `S29 H7 begin` / `end`)

`.cycle-bar`, `__controls` (the control bar inside it, since Lane H's
integration, which took `__group`, `__label` and the 560 px bar rule),
`__switches`, `.cycle-health` with its dot and five states; `.cycle-halving`, `.cycle-band`
with `.is-outline` and `.is-single`, `__agree`, `__part`, `.cycle-cone`
with its three hues, `__area`, `__edge`, `__part`, `.cycle-segment` with
its two dashed hues, `.cycle-top`, `.cycle-low`, `.cycle-label` with its
halving, segment and band forms and the 560 px rule; the aligned lines and
base line, `.cycle-count`, `.cycle-intervals`, the tables' cells and
badges, `.cycle-bands` with its event and part rows and `__reason`. Every
colour is a token.
<!-- S29 H7 end -->

<!-- S29 H8 begin -->
## Amendment 2026-11-13 — The range „Zyklus“, the card „‹Name›-Zyklus“, „Halving-Kette“ and „Jetzt lesen“ *(Sprint 29 H8, FR-58; ADR-0060 §11; ADR-0059 §4, §8, §11; board `mockups/ux-design-2026-11-12-sprint29/07` ①, ②, ③, ⑤, ⑥, D-6 Q1 to Q5; idea board `mockups/ux-design-2026-11-10-idea-i12/01`, A's shortcut)*

### The range „Zyklus“

- **Where:** a `.range-button` after „Max“ (`phx-value-range="CYCLE"`),
  **only while „Zyklen“ is on** and the view exists; a pushed „Zyklus“
  with cycles off changes nothing. Turning „Zyklen“ off on it returns the
  chart to the default range („1J“).
- **Its dates** (`CycleChart.cycle_range/1`, from the cycles read): from
  three months before the last confirmed halving to four months after
  **the later end of the next low's and the next top's bands** (board 07
  ⑥: the low band can end after the top band; today where neither has a
  band). **It reaches past today**, which no other range does: the chart
  takes the two dates as its axis' ends (`SecurityChart`'s `axis_from`,
  `axis_to`), so the axis labels read them.
- **Right of today** only the next halving's window
  (`rect.cycle-halving-window`, a 12 % warning-hued strip from its date to
  its end, behind the dashed estimate line, labelled „Halving ≈ ‹von› –
  ‹bis› (Schätzung)“), the bands with their labels and the cones into
  them, and **„heute“** (`line.cycle-today`, a muted dotted line, its label
  at the plot's foot, left of the line). The price line ends at the last
  close; it is never continued.
- **The address** carries the toggle: `cycles=1` while „Zyklen“ is on (the
  toggle patches it in and out; every link the page builds keeps it).
  Arriving with `cycles=1` — from the card, a link or a reload — turns
  cycles on and chooses „Zyklus“; on a security without the view it shows
  no toggle and the default range.

### The dashboard card „‹Name›-Zyklus“

One `section.workspace-section.cycle-card[data-role=cycle-card]` per
security with the cycle view, ordered by name, after „Fällig“ on the
populated Übersicht and after the counts on the empty one (a watched coin
needs no transaction). Its head is the `.section-head` of „Abgeschlossene
Trades“: the title „Bitcoin-Zyklus“ and the link „Im Chart öffnen →“
(`/securities/:id?tab=chart&cycles=1`), one click to the chart with cycles
on and „Zyklus“. Under it a `dl.cycle-card__events`, one row per event
(„Nächstes Tief“, „Nächstes Top“, the name in an 8 rem column): its
window, its price range (two places and the currency, as „Bänder und ihre
Teile“ prints it), its state in Q6's words and, on its own line, the parts
with their n („Top → Tief n = 2 · Tief → Tief n = 2“); an event without a
band says why in the disclosure's words. A last `.hint` says the band is
the range the stored cycles give, with n and both ends, and not a
forecast. **The privacy mode** hides the prices (the mask), the dates,
states and n stay. At 390 px the values wrap under the event's name.

### „Halving-Kette“ in „Wertpapier bearbeiten“ (Q1 to Q4)

Only when editing: a `fieldset.halving-chain-fieldset[data-role=
halving-chain]` below the master data and the note, above the footer — a
bordered block, the select at a field's width (≤ 22 rem): „Keine“,
„Bitcoin“, „Bitcoin Cash“, „Litecoin“. Under it, in 13 px muted lines
(`.form-help`, no padding inside the block):

1. **the help** for the chosen chain (`[data-role=halving-chain-help]`):
   for Bitcoin „Die Halvings dieses Wertpapiers kommen aus der
   Bitcoin-Kette. Zyklen im Chart ab zwei bestätigten Halvings.“; for a
   chain without a source „Für Litecoin liest die App keine Kette:
   Halvings werden von Hand als Ereignis „Halving“ eingetragen, oder von
   einem Agenten über die API. Die App prüft die Blockhöhe gegen das Intervall der Kette
   (840.000 Blöcke).“;
2. while the choice is the stored binding, **the count**
   (`[data-role=halving-chain-count]`, Q3 A — why the chart has no
   „Zyklen“): „1 von 2 bestätigten Halvings · Zyklen erscheinen im Chart
   ab dem zweiten“, or „4 bestätigte Halvings, das nächste ≈ ‹von› –
   ‹bis›“;
3. for a chain the app reads, **the health line** of the cycle bar
   (`CycleChart.health/1`, every state) with **„Jetzt lesen“** at its end
   (`.halving-chain__health`); for a refused URL (Q4 A) a line in the body
   colour (`[data-role=halving-chain-refused]`): „Es werden keine Halvings
   geschrieben.“, and for the operator's own URL „Eine eigene Instanz muss
   über https unter einer öffentlichen Adresse erreichbar sein; die
   Variable PORTFOLIXIR_BITCOIN_ESPLORA_URL wird beim Start gelesen und nie
   von der App geschrieben.“ The form is the one place this shows for a
   coin that never got a halving, and so has no cycle bar.

**The question before halving events go** (Q2 A, ADR-0059 §4): a choice
other than the stored binding on a security with halving events replaces
the lines with the dialog's `.alert-warning`
(`[data-role=halving-delete-warning]`, `role=alert`): „Ohne Halving-Kette
werden 5 Halving-Ereignisse gelöscht“ (or „Mit der Kette Litecoin werden
…“), „Sie gelten nur für dieses Wertpapier als Bitcoin:“, a list — „4
bestätigte Halvings (2013, 2015, 2017, 2019)“, „1 Schätzung (Block
1.050.000, ‹von› – ‹bis›)“ — and „Das Journal behält jede gelöschte Zeile.
Die Zyklen verschwinden aus dem Chart.“ The primary button reads
**„Speichern und 5 Ereignisse löschen“**; one click confirms, nothing
opens on top of the dialog. Choosing the stored binding again takes the
warning away. After the save the page's note adds „· 5 Halving-Ereignisse
gelöscht“.

### „Jetzt lesen“ (Q5)

`CycleChart.read_now/1` (`[data-role=chain-read]`): a small
`.button-ghost` „Jetzt lesen“ at the end of the health line, in the cycle
bar and in the form, only for a chain the app reads. It runs one
on-demand read (`Chains.refresh/2`) outside the page's process, reads
„Wird gelesen…“ while it runs, and its answer re-reads the health line, which is
where the result shows. Within ten minutes of the chain's last try it is
disabled and says „vor weniger als 10 Min. gelesen · wieder in ‹n› Min.“
(`[data-role=chain-read-wait]`, `Chains.refresh_wait/2`, the API's
`refresh.available_at`). At 390 px the health line wraps and the button
follows it.

### The `app.css` rules (between `S29 H8 begin` / `end`)

`.cycle-halving-window`, `.cycle-today`, `.cycle-label--today`;
`.cycle-card__events`, `__event`, `__parts` with the 561 px indent;
`.halving-chain-fieldset`, its label and `.form-help`, `.halving-chain__warning`,
`.cycle-bar__health` and `.halving-chain__health`, `.cycle-read`, `__button`,
`__wait`. Every colour is a token. The browser walk
(`test/browser/cycle_card_test.exs`) checks the card, the range „Zyklus“
and the question in both themes at 1200 and 390 px.
<!-- S29 H8 end -->

## Amendment 2026-11-13 — The cycle chart after the closing act *(Sprint 29's sprint PR, the design lens on Lane H; board `mockups/ux-design-2026-11-12-sprint29/07` ⑨, drawn before the fixes)*

1. **The basis under the chart** (`p.detail-tab-hint[data-role=cycle-basis]`,
   `CycleChart.basis_text/2`): while the bands are drawn on „Zeitachse“,
   under the chart's price-basis line, board 07 ④'s sentence in the
   security's currency, ending „Hülle der Teile, kein Mittelwert, keine
   Prognose.“; on „Zyklus“ ⑤'s range sentence before it. „Ausgerichtet“
   keeps its own line. The disclosure's sentence stays.
2. **„Zyklus“ is drawn on the logarithmic scale.** Choosing it, or arriving
   with `cycles=1`, turns „Logarithmische Skala“ on; the toggle turns it
   off. **A price axis never reads below 0:** the 5 % pad under the lowest
   price stops at 0 (in the privacy mode's percent, at −100 %); on the
   logarithmic scale the pad stays a twentieth under the lowest price. A
   series already in percent keeps its pad, and so does Wealth's value line,
   a value and not a price (`SecurityChart.chart`'s `price_axis?`, set by
   the security's charts only).
3. **Labels at the plot's edges:** a top's or low's label within 70 px of
   the plot's right edge ends at it (`text-anchor="end"`), within 70 px of
   the left edge starts at it; a low whose label would run off the floor
   puts it above its marker. In „Ausgerichtet“, a label that would cover
   one already placed (left to right, closer than 90 px across and 12 px
   up or down) steps a line away from its marker.
4. **A disabled „Jetzt lesen“** (`.cycle-read__button:disabled`) is muted on
   the muted surface, `cursor: not-allowed`, with no hover; the health line
   takes its own width (`flex: 0 1 auto`), so the button follows its
   sentence.
5. **„Bänder und ihre Teile“ at 1200 px:** only the figures (`td.num`) keep
   to one line, so „Woher“ wraps and the table fits its 954 px frame; a
   part that is absent (it has a reason) carries no „Teil“ or „vorläufig“
   badge.

## Amendment 2026-11-13 — Lane H's open prose on I1's rule *(Sprint 29's sprint PR, L5's walk on Lane H's screens; board `mockups/ux-design-2026-11-12-sprint29/07` ⑩, drawn before the fix)*

Each of Lane H's three free paragraphs keeps one visible sentence of at
most 25 words, its method behind the section ⓘ at the line's end
(`AppShell.section_info`, opening under its line as every basis line's ⓘ
does), so L5's walk passes them:

1. **The basis under the chart** (`div.detail-tab-hint[data-role=
   cycle-basis]`, `CycleChart.basis/1`, replacing item 1's sentence):
   „Rechenbasis: gespeicherte Tagesschlusskurse in ‹Währung›, Fenster von
   Halving zu Halving, Bänder aus den Abständen und Faktoren der
   gespeicherten Zyklen: keine Prognose.“; behind its ⓘ, on „Zyklus“ the
   range's sentence first, then the gaps and the halving day's close, the
   extremes and their anchors, and the band's rule („Hülle der Teile, kein
   Mittelwert“).
2. **„Bänder und ihre Teile“** (`[data-role=cycle-bands-basis]`): „Jedes
   Band: der Bereich, den Abstände und Faktoren der gespeicherten Zyklen
   von den aktuellen Ankern aus ergeben, mit n und beiden Enden: keine
   Prognose.“, „Nie ein einzelnes Datum …“ behind its ⓘ.
3. **„Ausgerichtet“'s line** (`[data-role=cycle-aligned-basis]`): the two
   axes; which close is the halving day's and that a window without one is
   left out behind its ⓘ.

The review seed's coin bound to Litecoin (step 24) brings the chart, the
bands and the card onto the review instance, and the walk opens its chart
as the card does (`?tab=chart&cycles=1`).

## Amendment 2026-11-19 — Where the axis starts *(Sprint 30 W1, idea I43; board `mockups/ux-design-2026-11-15-sprint30/01-axis-start`, answer C, adopted by the planning PR's merge; plan D-6, D-1 criterion 2)*

The shared line chart (`PortfolixirWeb.Components.SecurityChart`) spans its
axis from the window's lowest value, padded, to its highest; the stacked
chart (`StackedChart`) starts at 0. The same window read as a fall at
*Gesamt* and as a dent in the stack at *Kategorien*. The answer is both
halves of the board: a mark wherever an axis does not start at 0, and a
switch on Wealth's Total. The stack is never cut above 0: its areas would
no longer read as shares.

### The rule

**Wherever an axis that reads an amount does not start at 0, its foot
carries the axis-break mark.** In an amount: above 0. In percent of the
window's first value (the privacy mode, a security's percent view), where
the amount 0 is −100 %: above −100 %. An axis that starts at 0 or below
(0 is then on it), the logarithmic scale (it has no 0) and a series that
already is a percentage (TTWROR, with its zero line; the snapshot
comparison) carry none. So the mark stands on Wealth's Total at
„Ausschnitt“, on a security's price chart (main chart and the Overview's
small one), and on the privacy mode's percent axes of both; never on the
stack.

### Anatomy

1. **The mark** (`g.chart-axis-break`, `aria-hidden`, after the series and
   before the axis labels): the group sits at the plot's lower left corner
   (`translate(56 292)`); inside it `g.chart-axis-break__mark`, a
   15 × 13 patch (`rect`, `rx` 2) in `--color-bg`, the frame's colour,
   under two zigzags (`path`, two peaks each) in `--color-text-muted`,
   1.4 px, round caps and joins. It is sized in CSS pixels through
   `--chart-upx`, so it is 15 × 13 px at every chart width. While the
   values stand in the gutter it is centred 8 px inside the plot, so it
   breaks the bottom grid line where the plot begins and leaves the lowest
   value label beside it; while they stand inside the plot
   (`data-axis-inside`, J5 A rule ③; at 390 px) it moves into the empty
   gutter, its right edge on the plot's edge. The lowest value stays.
2. **The words**: the mark is decorative, so the chart's accessible name
   says it: „‹name› · Achse ab ‹lowest value label›, nicht ab 0“ („Wert im
   Zeitverlauf · Achse ab 76.033, nicht ab 0“; in the privacy mode the
   label in percent, „… ab -0,8%, …“, no amount).
3. **The switch** („Achse“, `data-role="stack-axis"`, a segmented control
   in the stacked chart's bar after „Ebene“, the bar's group
   `#stack-axis-label`): „Ausschnitt · ab 0“, default „Ausschnitt“. It
   stands only at *Gesamt* without a filter in *Wert*: not in
   „% (TTWROR)“ (a return is no amount, and its line has its zero line),
   not at a stacked level, not in the privacy mode (its axis reads in
   percent; „ab 0“ would be −100 %). A security's price chart has no
   switch: a price from 0 rarely shows anything, and its axis never falls
   below 0 (board 07 ⑨).
4. **„ab 0“** draws the line on the stack's axis (`ChartAxis`, shared by
   both charts): from 0, or the lowest value where it is below 0, to the
   highest value plus 5 % of the span, the ticks the multiples of the
   stack's round step (1, 2, 2.5 or 5 times a power of ten), „0“ among
   them, printed with the step's places; no mark. The line then runs on the
   top edge of the stack at *Kategorien* for the same window, day by day
   (`wealth_axis_start_live_test.exs` compares every drawn day to a
   hundredth of a viewBox unit). *Amended 2026-11-19 (Sprint 30 closing
   act, design critic, finding 1):* the line takes the stack's axis for
   the same window whole, its floor included: where a band dips below 0
   (an overdrawn cash account), the floor is the stack's, one round step
   under that band's lowest edge, and the top the stack's highest edge
   plus 5 % of that span, read from the stack's own bands
   (`StackedChart.value_axis/1`; until they land, the line spans its own
   values from 0). The line then runs on the stack's top edge on every
   day without a band below 0, and on a day with a band below 0 it runs
   that band's depth below the top edge, since the total is the bands
   above 0 less the one below; the test asserts both, day by day, on a
   window with an overdraft. *Amended 2026-11-20 (Sprint 30 closing act,
   UAT persona, finding 2):* the area under the line (`path.quote-area`)
   closes at 0, not at the plot's foot, wherever the axis reaches below 0,
   so it reads as the amount and is shaded below 0 only where the line
   is; at „Ausschnitt“, in the privacy mode and on a percent series it
   still closes at the foot.

### The URL

`axis=zero` right after `level=`, only when chosen (the amendment of
2026-11-07, "Placement and URL"); „Ausschnitt“ is never on the address, and
any other value reads as „Ausschnitt“. The bar's links, the series switch
and the period keep it.

### At 390 px *(board ⑤)*

The bar's fold 780 and floor 380 hold: at *Gesamt* with „Achse“ it is one
line at 1200 and 900 px, the label column at 1024 px and the labels above
at 390 and 320 px, in Inter and in DejaVu Sans
(`stack_axis_layout`, `test/browser/control_bar.js`); the same walk
measures the mark at 15 × 13 px on the bottom grid line, in the gutter at
390 px.

### The `app.css` rules (between `S30 W1 begin` / `end`)

`.security-chart .chart-axis-break__mark` (`transform-box: fill-box`,
centred, `translate(8px × --chart-upx) scale(--chart-upx)`; under
`.chart-frame[data-axis-inside]` the translate is −8 px),
`.security-chart .chart-axis-break rect` and `… path`. The chart export
bakes `transform`, `transform-box` and `transform-origin` already
(`_CHART_EXPORT_PROPS`).

### What it does not change

The API and the MCP tools: an axis is how a figure is drawn, not a
figure. The stack's own axis, picture and privacy mode. The TTWROR series.

<!-- S30 T3 begin -->
## Amendment 2026-11-19 — Übersicht: the card „Tops und Flops“ *(Sprint 30 T3, FR-59, idea I32; ADR-0061 §9; board `mockups/ux-design-2026-11-15-sprint30/04-tops-flops`, A, stacked as A1; plan D-12)*

`PortfolixirWeb.Dashboard.MoversCard`, drawn by the Overview, which reads
it in the background. Every figure on it is
`Portfolixir.Portfolios.Performance.Movers.read/3` for the Overview's scope
(the default view, else Everything) and the chosen window, the read `GET
/api/v1/views/:view_id/movers` and `GET /api/v1/movers` answer, so the
screen and the agent read one ranking.

### Placement and URL

- **Directly under the KPI strip**, before „Abgeschlossene Trades“ (A;
  flip „Tops/Flops auf Vermögen“): the value card and the strip name the
  scope's return, the card says right under them which names moved it, in
  the same scope; the trades count over every depot.
- **The window is in the address**: `movers_period` (`day`, `week`,
  `month`, `quarter`, `ytd`, `1y`), each chip a patch link to
  `/?movers_period=…`. Without it, or with a value the card does not know,
  the card opens on **Tag**, the window ADR-0061 §8 reads per Overview
  render.

### Anatomy, top to bottom *(inside `section#dashboard-movers.movers`)*

1. **The head** (`.section-head`): „Tops und Flops“ with the section ⓘ
   (I1), which holds the method: the price return's formula (the last
   stored close in the period ÷ the close before it − 1, both in EUR at
   their day's rate, income and costs not counted), the contribution's
   (as „Beitrag je Position“ in Vermögen, sold positions counted), five per
   half and the split under ten with no name in both halves, what has no
   answer, and what „Tag“ means. At the head's end **„In Vermögen ansehen
   →“** (`.kpi-summary__link`, as „Alle Trades →“): Vermögen at
   `/portfolio?from=<from>&to=<to>`, the contribution's own window (`S + 1`
   to `T`; on „Tag“ the one day `D`), so its table shows the same
   contributions. No `view=`: an Overview link does not change the view
   Vermögen remembers (#1081's rule, D-3); where that view is not the
   card's, the sentence under the basis line (3) says so. No link while
   the card is empty, or on „Tag“ without a day `D`.
2. **The bar** (`div.control-bar[data-role=movers-bar]`), DESIGN.md's
   "Labelled controls start on one edge" as the shared
   `PortfolixirWeb.ControlBar.bar/1` (fold 560, floor 380): one group
   **Zeitraum**, a segmented control of patch links **Tag · Woche · Monat ·
   Quartal · YTD · 1J** (`aria-current` on the active one).
3. **The basis line** (`p.summary-basis[data-role=movers-basis]`, one
   sentence): „Ansicht ‹Name› · ‹Fenster›: Schlusskurs ‹S› bis ‹T› · in EUR,
   aus gespeicherten Schlusskursen und Buchungen“; on „Tag“ „Ansicht ‹Name›
   · Tag: seit dem vorigen Schlusskurs jedes Wertpapiers, die Daten an der
   Zeile; Beitrag am ‹D› · in EUR“ (without the contribution's clause when
   no close is stored). Under it, only where the view Vermögen remembers is
   not the card's and the link stands, one sentence
   (`p.hint[data-role=movers-wealth-view]`), as the wealth card's note has
   it: „Vermögen ist gerade auf die Ansicht „‹gemerkt›“ eingegrenzt; diese
   Karte zeigt „‹Ansicht der Karte›“.“, both names in `<bdi>` (Sprint 30
   closing act, correctness lens, finding 2).
4. **Two columns** (`.movers__grid`), **„Kursrendite“** first, **„Beitrag“**
   beside it, each an `h3` over **„Höchste“** and **„Niedrigste“**
   (`h4.movers__half`, a half left out when the split gives it none), each
   half an `.attention-list` of `.attention-item` rows linking to the
   security's page: the name left, the figure right.
   - A price row's figure is the signed percent with one decimal in its
     sign colour. On „Tag“ its sub-line (`.attention-item__sub`, not a
     tooltip: a phone has no hover, board 04 ⑤) names its two closes with
     their weekdays, „Do 12.11.2026 → Fr 13.11.2026“; on another window it
     names „letzter Kurs ‹Datum›“ where the last close is before the
     window's end.
   - A contribution row's figure is the signed amount in EUR in its sign
     colour, the contribution table's bar under it (`.drift-bar`, 110 px,
     the largest listed filling 45 %; none for a figure that reads 0,00).
     A position sold in the window carries **„verkauft“**
     (`badge--neutral`, as „ohne Bestand“ under „Fällig“); one that counted
     zero on some days the table's marker („3 Tage mit 0 bewertet“). No
     rank numbers. On „Tag“ the contribution is the one day `D` the basis
     names, so its rows carry no dates (ADR-0061 §3; board 04 ⑤ drew each
     row's price dates there too).
   - **Under each list the count without an answer**
     (`p.movers__count`): „2 ohne Kursrendite: 1 ohne Kurs zu Beginn,
     1 ohne Wechselkurs“ per reason (also „ohne aktuellen Kurs“ and „mit
     nur einem Schlusskurs“), and „1 Position an keinem Tag des Zeitraums
     bewertet“, a position the read counts, never ranks (ADR-0061 §4). No
     line when everything has a figure; a column with no ranked entry
     says „Keine Zahl in diesem Zeitraum.“
5. **States.** While the read runs, the block skeleton under the bar
   (`p.section-skeleton`, `aria-busy`), on every window change too, the
   bar staying; a failed read is a problem note („Tops und Flops konnten
   nicht geladen werden.“); a scope that holds nothing and in which no
   position moved keeps the bar and reads „Keine Bestände in dieser
   Ansicht.“ (board 04 ⑤). Fewer than ten entries split as the read
   splits them: six securities read three over three, one reads one
   „Höchste“ and no „Niedrigste“.

### Under 640 px of the card *(A1; flip „Tops/Flops umschaltbar am Handy“)*

A container query on the card (`container: movers`) stacks the columns,
„Kursrendite“ over „Beitrag“, whenever the card is narrower than 640 px,
which it is at every window under 560 px. The bar leaves under 560 px, as
the drift bar does everywhere; the figure and its sign colour stay. The
control bar takes its labels above under its floor of 380 px, and below
380 px of the card the six chips share the card's width with a 4 px inset,
as „Nach dem Verkauf“'s comparison does: at the 9 px inset the row reached
2 px (German) and 6.5 px (English in DejaVu Sans) past a 320 px screen.

### The privacy mode *(board 04 ④)*

The card follows the rule for money: every contribution is the app's
`pf-mask` (`Format.signed_decimal/3`), with no „EUR“ after it; its sign
colour, its order and its bar's width stay, as the contribution table keeps
its `drift-bar` widths. The price returns, the dates, the basis line and the
counts stay as they are: the count lines name no amount.

### The `app.css` rules (between `S30 T3 begin` / `end`)

`.movers` (the container), `.movers .section-head`, `.movers >
.summary-basis`, `.movers__grid` and its 640 px container rule, `.movers__col
h3`, `.movers__half`, `.movers__count`, the right-aligned figure, the badge
after the name, `.movers__figure .drift-bar` and its 560 px rule. Every
colour is a token.
<!-- S30 T3 end -->

## Amendment 2026-11-19 — The Wealth polish pass *(Sprint 30 W2, issue 1366; board `mockups/ux-design-2026-11-15-sprint30/02-wealth-polish`, answer A for ①, adopted by the planning PR's merge; plan D-7)*

Each line of „Polish: Wealth“ whose fix changes the picture, in the
board's numbering. The other lines change no picture: a tapped sunburst
slice leaves no floating tooltip (the hook listens to pointer events and
shows none for a touch; the centre is the touch device's tooltip, issue
793), `sync_rates` is refused by the server while its sync runs, the
no-price note links `?dq=missing_quote&holding=held`, and a test's FX
rate no longer moves with the calendar.

### ① The positions table at 1200 px

- **A note's first phrase never breaks** (`span.cell-note__lead`,
  `white-space: nowrap`: „ohne Wechselkurs“, „kein Preis“,
  „Handelspreis“; the rest follows after „ · “).
- **The note stays right-aligned under its figure and may reach 9 rem
  left** past its column (`td.num .cell-note { margin-left: -9rem }`), into
  the empty space under the neighbour's figure: no row carries notes in two
  adjacent cells, so it adds no width to its column.
- **The depot is one line** (`span.cell-depot`, `display: block;
  max-width: 7rem`, an ellipsis past it, the whole name in its `title`).
- **The Security column's floor drops from 12 rem to 9.5 rem**, the room
  the one-line depot takes (with 12 rem the table was 956 px in 922).
- **Measured** on the review seed at 1200 px, sidebar open, #1322's eight
  columns: noted rows 49 px (64 to 99 before), a row whose name wraps
  taller only by its name; the table 922.8 px in the 922 px scroller in
  Inter, the board's „922 in 922“, with no margin to spare (the twin tag
  „ISIN XS…“, the twelve-digit quantity and „60.000,00 EUR“ set the
  columns' floors); in DejaVu Sans, the fallback, 940 px, where the
  scroller stays the fallback (UX-DR15).
  `test/browser/wealth_polish_test.exs` (`holdings`) measures it.

### ② The stacked chart's gutter

The stack stands beside its legend, 560 px wide at 1200 px, where its old
gutter of 56 viewBox units was 33 px and its values (32 px for „80.000“)
moved inside the plot over a heavy halo. **The stack's gutter is 88
units** (51 px there): the values stand outside, right-aligned 6 units
before the plot. 88 units carry a value of seven characters („−20.000“,
38 px in the 9 px mono) with 4 px of air from a chart of 492 px up, so the
stack names that width in `data-axis-inside-below="492"` and the
`ChartScale` hook moves its values inside only below it (or when a value is
wider than the gutter); every other chart keeps 760. The lines chart
(„% (TTWROR)“) keeps 56: its values are short percents.
*Replaced by the amendment of 2026-12-09 (Sprint 38 K3): the stack's values
stand in the plot's gutter outside it at every width, never inside; the
lines chart keeps the rule above.*

### ③ A band below zero, shallower than one step

Where a band dips below zero, **the plot reaches down to the next round
step under it** (`ChartAxis.floor_below_zero/3`), labelled, so the depth
reads against a tick („−25.000“ under a cash dip of −11.865 at steps of
25.000). The step is the one the data's range asks for; the floor is the
lower of the money's and the privacy mode's whole-percent floors, so both
modes keep one picture (the stack's rule since D2) and each has its tick
below zero. A stack that never dips keeps its range from 0.

### ④ Allocation's TTWROR while a fresh walk computes

While the performance walk recomputes over a superseded series
(ADR-0032 §6; Holdings labels it with its stale banner), the summary
line's TTWROR is the app's busy placeholder (`strong.value-slot-pending`,
`aria-busy`, `data-waits="performance"`: the skeleton and „wird
berechnet“, `display: inline-flex` on the line) and the line is
`aria-busy`; a failed recomputation reads „—“.

### ⑤ The crash windows at 390 px

Beside the windows table, `ul#crash-windows-phone-rows.phone-rows`
(UX-DR27; the 560 px block hides `#crash-windows-table-wrapper`): per
window the name (or „ohne Namen“, italic, muted) over „Hoch ‹date› → Tief
‹date›“, then the kind badge, for a detected window „Lücke, Tage: n“, and
the actions (one component with the table's); on the right the decline
over „erholt am …“ or „läuft“, a manual window „—“. The ongoing row on the
warning tint. (The names without a window keep their tables on a phone.)

### ⑥ Risiko without a portfolio

Under the empty line, **the Crashes section over the whole catalogue**
(`catalogue_only`): no „Wertpapiere“ group in the bar, in place of „Im
Depot ansehen“ the hint „Ganzer Katalog“, no „im Depot“ badge; the
windows, the crash benchmark's choice and the forms as with a portfolio.

### ⑦ „Namen ohne Fenster“

One table per reason, each under its own sentence with the count first
(`[data-role="crash-unmatched-closes"]`, then
`[data-role="crash-unmatched-hidden"]`): „1 Name: Die Kurse haben sich
geändert, an diesem Tag beginnt kein erkanntes Fenster mehr. Ein Name wird
nie geraten einem anderen Fenster zugeordnet.“ and „2 Namen: ausgeblendet,
weil ein anderer Crash-Benchmark gewählt ist; sie kehren zurück, sobald
ihr Benchmark wieder Crash-Benchmark ist.“ („… weil kein Crash-Benchmark
gewählt ist; …“ while none is). The muted „kehrt zurück …“ beside each
benchmark goes; the actions may wrap inside their cell, each whole, so
each table keeps to its 922 px wrapper at 1200 px.

### The review seed

Step 25 of `priv/demo/finding_surfaces_seed.exs` carries the two cases
the board drew by hand: „Demo Cash“ overdrawn by 11.865 EUR on two days
45 days back, and „Vanguard FTSE All-World UCITS ETF USD Acc“ as the crash
benchmark, whose seeded closes detect a window.

## Amendment 2026-11-21 — The widget, its sizes, the compact type floor and the width classes *(Sprint 31 D8, FR-60, idea I56; ADR-0062 §1, §4, §6; idea boards `mockups/ux-design-2026-11-21-idea-i56` 01 (the widget), 03 (the grid), 05 (the period tag) and 06 (the compact forms and the width classes), as the owner answered them; planning board `mockups/ux-design-2026-11-21-sprint31/01` ① and ④; plan D-4)*

The dashboard's look as Sprint 31 built it (D3 the page and the frame, D4
the four widgets, D5 the period, D7 the menu), read from
`PortfolixirWeb.Dashboard.Widget.frame/1` and the `app.css` blocks
between `S31 D3 begin` and `S31 D7 end`. EXPERIENCE.md's amendment of the
same day says how the period and the edit mode behave; ADR-0062 says why.
Where the build and the boards differ, the difference is named below
rather than absorbed. **Updated by Sprint 31's closing act** (the
accessibility lens Y1 to Y5, the design critic DS1 to DS5; board
`mockups/ux-design-2026-11-21-sprint31/02`, drawn before the fixes): the
frame, the head, the height budgets, the edit mode's catalogue and the
compact targets below say what the closing act built.

### The widget's frame, top to bottom *(board 01's five parts; inside `section.dashboard-widget`)*

- **The frame**: `section.dashboard-widget.widget--{s|w|m|t|l}`, named by
  its title (`aria-labelledby`), carrying `data-widget-kind`, `data-size`,
  `data-col`, `data-row` and its place as CSS custom properties
  (`--widget-col`, `--widget-row`, `--widget-w`, `--widget-h`). A card:
  1 px {colors.border}, {rounded.lg}, {colors.bg-elevated}, the small
  shadow, padding {spacing.3} {spacing.4}, its parts {spacing.3} apart
  ({spacing.2} at S in the wide form). A **flex column**: the parts one
  under the other, the footer's auto margin setting it at the frame's foot
  when the row is taller than the widget (DS1; before, the frame was a
  grid and the footer floated mid-frame).
  The frame draws no figure of its own; every figure is the kind's body's,
  from its source read.
- **The head** (`div.section-head.widget__head`, one row, never wrapping
  as a whole): the title block (`.section-title`, which wraps) and the ⋯
  at its right.
  - **The title**: `h2`, the h3 weight, line height 1.2, the kind's
    translated title („Gesamtwert“, „Allokation und Drift“ …): **15 px in
    the wide form**, 17 px in the compact and medium classes (DS3; the
    compact type stays the owner's call). In the wide form the title block
    is a small grid: the title and its ⓘ on one line, the period tag under
    them at the left; the head's gap is {spacing.2}.
  - **The ⓘ** beside it: the section ⓘ of the 2026-11-02 amendment
    (`AppShell.section_info`), holding the source's computation basis,
    never a figure; its label names the widget („Zu „Wertentwicklung““).
  - **The period tag** (`span.widget__period`, `data-period-state`): a
    quiet pill, 12 px, weight 600, padding 1 px {spacing.2}, never wrapping
    inside itself; **under the title at the left in the wide form** (DS3),
    at the title block's end in the compact form, going under the title
    where both do not fit, never past the frame. Three states, each its own look so a pinned figure is never read
    as the dashboard's (board 05 A):
    - **follows** (`--follows`): outlined in {colors.border}, muted text:
      „folgt · 3M“; where the kind answers the period with its own nearest
      window, the window follows an arrow: „folgt · 3M → Quartal“;
    - **pinned** (`--pinned`): no border, {colors.accent-soft} behind
      {colors.accent} text, weight 700, the pin as a glyph the screen reader
      skips: a pin drawn in the stroke set (`AppShell.icon/1`'s `:pin`,
      12 px, in the mark's colour; never the emoji, Sprint 41 K1) before
      „eigener: Max“ (and „… → 1J“ where translated);
    - **none** (`--none`): a dashed {colors.border-strong} outline:
      „ohne Zeitraum“, **drawn only in the edit mode**, where it helps
      placing; on the grid the ⋯ menu says it (DS3).
  - **The ⋯ menu** (`details.widget__menu`, „Menü für „‹Titel›““): a
    30 × 30 square, 44 × 44 under a coarse pointer and in the compact
    class, muted until hovered or open;
    its panel opens under it at the widget's right edge, at most
    min(18 rem, the window less 2 rem) wide, 14 px. On a stored dashboard
    it holds „Folgt dem Dashboard (1J)“ (a ● in the accent while it does),
    the head „Zeitraum festlegen“ (12 px, uppercase, a rule above it) and
    the kind's periods in four columns (13 px, 32 px tall, 44 px under a
    coarse pointer; the pinned one filled in the accent). On a template it
    holds the dashboard's period, „Anpassen“ and the note that a template
    is read-only; a kind without a period says „Dieses Widget hat keinen
    Zeitraum.“ The edit mode's actions (D6) join this menu.
- **The controls** a kind keeps of its own, shared by both forms: today
  the switch „Im Depot · Katalog“ of „Crashes im Vergleich“
  (`.widget-switch`, the active option filled in the accent).
- **A shared part**: a data note or a status region both forms show, drawn
  once so no id is drawn twice; a kind of one form (the cycle card of
  „Bitcoin-Zyklus“, `.widget--single-form`) draws its whole body here —
  in the widget the card names its security in a 13 px sub-line, no
  heading of its own, and the frame's footer holds „Ganze Ansicht →“ to
  its chart (DS5). *Replaced by the amendment of 2026-12-09: „Bitcoin-Zyklus“
  draws its own picture on the shared plot, no card.*
- **The body, in two forms**: the wide form (`div.widget__wide`,
  `data-form="wide"`), drawn at the item's size on the grid, and the
  compact form (`div.widget__compact`, `data-form="compact"`), the kind's
  own narrow layout at phone type (below). The width class picks which one
  shows; the page never draws both. *Replaced by the amendment of 2026-12-11: a sized tile
  (S, M, L, XL) draws its one form, the wide form, in every class, and the
  frame draws a compact form for a section („Zeile“, „Ganz“) only.*
  *Replaced by the amendment of 2026-12-16: a section draws its one form in every class too; no frame
  draws a compact form.*
- **The footer** (`footer.widget__foot`): a rule above it, 13 px muted,
  pushed to the frame's foot (`margin-top: auto`); the scope on the left
  (`data-role="widget-scope"`: the view the widget reads, „Alle Depots,
  unabhängig von der Ansicht“, the crash benchmark), the way on to the
  right, in the accent, weight 600, underlined on hover: „Ganze Ansicht →“
  (the full size), or the source screen („In Vermögen ansehen →“, „Ziele
  bearbeiten →“, „Alle Fenster →“, „Vergleichen →“, „Alle Trades →“,
  „Prüfen →“). In the compact class each footer link is a 44 px target.
  *Replaced by the amendment of 2026-12-16: the footer's link at the right leads only to a form
  or a worklist, named for what is done there („Ziele bearbeiten →“,
  „Regeln bearbeiten →“, „Neuer Snapshot →“, „Vergleichen →“,
  „Wertpapiere prüfen →“); „Ganze Ansicht →“ and the links to the source
  screens are gone, and „Vergrößern“ in the head shows the full size in
  place.*
- **The widgets the closing act reshaped for their row** (DS1, DS2, DS5):
  „Gesamtwert“ at S draws its figure itself, no `.stat` card inside the
  card — the total and its currency (24 px), the change over the item's
  period, the sparkline (24 px), then the note on what the total leaves
  out as **one line** with „Details →“, cut with an ellipsis (the whole
  sentence its tooltip), its footer one line („In Vermögen →“);
  „Datenqualität“ at S names at most three findings, the most severe
  first, a line each, and its footer „+n weitere“ beside „Prüfen →“;
  „Fällig“ at S says its set and window short („Ganzer Katalog · nächste
  30 Tage“), the next two dates on a line each (date, then the name cut,
  ○ for a security without a position) and the rest behind „+n weitere“,
  a disclosure in the widget, since no screen lists the upcoming dates; „Abseits des Ziels“ at S leads with the count of the categories
  off target („5 Kategorien“), then „außerhalb ±5 pp“ and its basis at
  13 px, and its list is the new size M's; „Tops und Flops“ in the wide
  form shows one ranking at a time behind a switch „Kursrendite ·
  Beitrag“ the browser holds, the ranking's highest and lowest side by
  side, four rows each, a name on one line, the rest behind „In Vermögen
  →“ (the bars give way); a crash figure never breaks, and every
  dashboard percentage is written with „%“ attached („−3,1%“).

### The sizes, on the 12-column grid *(ADR-0062 §1, §4; `Portfolixir.Dashboards.Widgets.dimensions/1`)*

| Size | Columns × rows | On the grid at 1200 px, the sidebar open |
|---|---|---|
| **S** | 3 × 1 | 222 px wide |
| **W** | 6 × 1 | 456 px wide |
| **M** | 6 × 2 | 456 px wide |
| **T** | 4 × 3 | 300 px wide |
| **L** | 8 × 3 | 612 px wide |
| **full** | its own page | reached through „Ganze Ansicht →“; never an item on the grid |

A kind lists the sizes it supports (the catalogue, „Alle Widgets“, shows
them as chips); a layout item names one of the grid sizes. The width is
the span's: `w` columns and the `w − 1` gaps between them
(`grid-template-columns: repeat(12, minmax(0, 1fr))`, gap {spacing.3}).
At S, „Gesamtwert“ stacks its four strip figures one under the other, a
list row's figure goes under its name where both do not fit, and the
decorative drift bar gives way (its sign and words stay); at T the drift
table's bar gives way the same way, its cells pad {spacing.1} on each side
(else {spacing.1} {spacing.2}) and a category's name may break anywhere,
so the table fits its 266 px at 1200 px in Inter and in DejaVu Sans; its
figures never break.

**The row is not a fixed height; each size has a budget.** The grid's
rows are `minmax(7rem, auto)`: a row is at least 7 rem and grows to its
tallest widget, so a size's row count says where a widget starts and how
many rows it spans, not how tall it is. Board 03 drew a fixed row unit
(112 px); the build lets the content set it, and holds each size to a
**height budget** taken from the board's rows: **S and W ≈ 112 px, M ≈
236 px, T and L ≈ 360 px** (DS1). The width walk asserts at 1200 px, in
both fonts, that no template widget on the review seed, none excepted,
is taller on its own than twice its budget, and that every footer stands
at its frame's foot. Measured after the closing act (review seed,
1200 px, Inter): „Gesamtwert“ S 217 px (was 367), „Datenqualität“ S
about 178 px (was 324), „Fällig“ S 194 px (was 460), „Abseits des
Ziels“ S about 214 px (was 654), „Tops und Flops“ M 409 px (was 1055),
„Allokation und Drift“ T 414 px, „Crashes im Vergleich“ M 357 px,
„Verkaufsrückblick“ M 452 px, „Wertentwicklung“ L 570 px; row 1 is
218 px.

### The compact type floor *(ADR-0062 §6; board 06)*

*Replaced by the amendment of 2026-12-11 where it says „the compact form“ of a sized
tile: both narrow classes now draw a sized tile's one form at this step
of the type tokens; a section's compact form keeps it.* *Replaced by the amendment of 2026-12-16: no section draws a compact form
either; a section's one form takes this step in both narrow classes.*

The compact form is drawn at phone type, the same in the compact and the
medium class:

- **text 15 to 17 px**: a row's name and the compact form's base 16 px
  (`.widget__compact`, `.widget-row`), a total's label and sub-line 15 px,
  the compact switch's options 15 px, the title 17 px;
- **figures 22 to 30 px**: a total's figure 28 px (`.widget-total__figure`,
  its currency suffix 15 px), a widget figure 28 px in the compact form
  (26 px in the wide one); a list row's figure 17 px, as a row figure, not
  a key figure;
- **nothing under 12 px**: the quiet parts sit between 12 and 13 px — the
  period tag 12 px, a row's second line, the footer and a compact form's
  group heading (uppercase) 13 px, the tab bar's labels 12 px;
- **tap targets at least 44 px each way**: a compact row (`.widget-row`),
  the compact switch, the period strip's chips (44 px wide too), the tabs,
  the rows of „Mehr“ and of the dashboard switcher, and — whatever the
  pointer, under 600 px (Y5) — „Bearbeiten“, „Zurücksetzen“, „Fertig“,
  „Anpassen“, the scope „Alles ▾“, a widget's ⓘ (a 44 px box around the
  glyph, its circle dropped) and ⋯, the footer links, and „hinzufügen ›“
  on „Alle Widgets“. Only the targets grow; the type stays. The width walk
  holds them at 375, 393 and 440 px.

The width walk (`test/browser/dashboard_widths.js`) holds the floor on
every visible text of the grid, the dashboard's bar and the tab bar at 375,
393 and 440 px, and on the compact forms of the medium class, in Inter and
in DejaVu Sans; an SVG text counts at the size it is drawn. **A data note's
severity word is 12 px inside a widget** (`.dashboard-widget
.data-note__word`, the `S31 D8` block); it stays 11 px on the other
screens. The walk found „Achtung“ at 11 px in the compact form of
„Verkaufsrückblick“ (`[data-role='trades-card-excluded']`) and fails it.

### The three width classes *(ADR-0062 §6; board 06; CSS px stand for the ADR's pt)*

*Replaced by the amendment of 2026-12-11 for the widgets' column of this table: one
column under a 600 px window, a grid of two units from a 600 px window to
a 720 px dashboard, the 12-column grid from a 720 px dashboard, a sized
tile in its one form in each. The menu's column and the rest stand.*

The class is the window's, chosen in CSS by its width (and, for the short
wide window, its height); nothing of the device is read.

| Class | Window | The widgets | The menu |
|---|---|---|---|
| **compact** | under 600 px | one column of compact forms in reading order (`.dashboard-grid` a one-column grid, {spacing.3} apart) | the tab bar at the foot |
| **medium** | 600 to 999 px | two columns of compact forms, filled column by column in reading order (`columns: 2`, each widget whole in its column, {spacing.3} under it) | the burger and the off-canvas sidebar below 901 px, the sidebar from 901 px |
| **wide** | from 1000 px | the 12-column grid, each widget at its `col` and `row` with its size's span, the wide form | the sidebar |

- **Reading order** is the layout's by `row`, then `col` (§4); the page
  draws the widgets in it, so the columns and a screen reader meet them in
  the order the grid shows.
- **The page around the widgets**: padding {spacing.4} clamp(16 px,
  2.4 vw, 28 px) {spacing.6}; above them the dashboard's bar: the scope
  („Gesamt ▾“, a disclosure), the period (1T … Max, a segmented control at
  the row's end) and, on a template, the banner „Vorlage · mitgeliefert, nur
  lesend“ with „Anpassen“. Under 600 px the period takes a row of its own,
  a strip that scrolls sideways under the thumb (snap, no scrollbar), its
  chips 15 px and 44 px tall; the page itself never scrolls sideways.
- **The compact menu** (under 600 px; planning board ④): a bar of four
  tabs fixed at the foot, 56 px plus the safe area, a rule above it; each
  tab at least 44 px, its icon 20 px over a 12 px label, the active one in
  the accent. „Mehr“ opens a sheet (a native popover) above the bar, its
  rows 44 px and 16 px; the title in the top bar becomes the dashboard
  switcher; the burger gives way. The page ends above the bar.
- **The short wide window** (a phone turned sideways, an unfolded folding
  phone, a split screen: at most 900 px wide, at most 540 px tall, in
  landscape): the bar becomes a **rail at the side**, 72 px
  (`--sidebar-rail`) plus the safe area, its tabs one under the other, the
  page beside it; „Mehr“ opens beside the rail, the full height,
  min(360 px, 70 vw) wide. Its widgets fall into the class their width
  gives (at 844 × 390, the medium class's two columns). The period stays
  in the dashboard's bar, at the row's end as in every window from 600 px.
  A rail tab pads {spacing.1} on each side and a long label breaks within
  its 64 px line (hyphenated where the browser knows the language), at
  12 px.
- **Where the tab bar or the rail is the menu**, the off-canvas sidebar,
  its toggle and its backdrop are hidden (`visibility`), so no tab stop is
  off screen; up to 900 px the closed sidebar is hidden once it has slid
  out, so its shadow no longer bleeds into the page (Y2).
- **The edit mode's catalogue** (DS4; board 02 ④): from 1400 px it stands
  beside the grid (15 rem, sticky); **between 1000 and 1400 px it is a
  drawer over the page**, closed until „Widget hinzufügen“ in the bar
  opens it, min(20 rem, 90 vw) wide at the window's right edge, the panel
  shadow, its × at the title (Esc closes it too), so the grid keeps the
  width it has outside the edit; in the medium class it stays under the
  grid. Its kinds' sizes are chips, as on „Alle Widgets“. „Leer
  beginnen“ opens the new dashboard in the edit mode with the catalogue
  open.
- **The bar and the grid** stand {spacing.4} apart: an empty status
  region (`.dashboard-status:empty`) is out of the flow (DS2; it took a
  44 px band). „Alle Widgets“' search field has the same {spacing.4}
  under the top bar.
- **A table's header in a wide widget stays 11 px** (uppercase,
  letter-spaced), the house table head on every desk screen (F3, decided
  in the design pass): the 12 px floor is the compact class's, and the
  compact forms draw rows, not tables.

### Measured *(the width walk, review seed, the template „Überblick“)*

- 375 × 667, 393 × 852, 440 × 956: eleven widgets in one column at 16 px
  from the edge, the page as wide as the window, 234 texts measured, the
  smallest 12 px.
- 760 × 580 and 834 × 1112: two columns (at 18 and 386 px, at 20 and
  423 px), filled column by column; 844 × 390: the rail, two columns
  beside it.
- 1200 × 900, the sidebar open: the 12-column grid at the template's
  places, every width the span's within a pixel, no overlap, nothing in
  a frame wider than it. (Before the `S31 D8` block, the drift table of
  „Allokation und Drift“ at T reached 10 px past its frame in DejaVu
  Sans.)

## Amendment 2026-11-25 — Apple's widget families, fixed rows and the size rule *(Sprint 32 E4, FR-60, ideas I57 and I58; ADR-0062's amendment of 2026-11-25, point 3; planning boards `mockups/ux-design-2026-11-25-sprint32/01` ④, 08 and 09; plan D-13)*

This replaces the table „The sizes, on the 12-column grid“ and the
paragraph „The row is not a fixed height; each size has a budget“ of the
amendment of 2026-11-21; the rest of that amendment stands.

### The families, on the 12-column grid *(`Portfolixir.Dashboards.Widgets.dimensions/1`, `family/1`)*

| Size | Family | Columns × rows | At 1200 px, the sidebar open |
|---|---|---|---|
| **S** | small | 3 × 2 | 222 × 236 px |
| **M** | medium | 6 × 2 | 456 × 236 px |
| **L** | large | 6 × 4 | 456 × 484 px |
| **XL** | extra large | 12 × 4 | the grid's width × 484 px |
| **full** | — | its own page | reached through „Ganze Ansicht →“; never an item on the grid |

*Replaced by the amendment of 2026-12-16 for the row `full`: the full size opens in place
on its dashboard, in the form `Widgets.full_form/1` names, through
„Vergrößern“ in the head; still never an item on the grid.*

- **One square unit, every size a multiple of it** (S is 3 columns by 2
  rows), as Apple's WidgetKit families are; native widgets (I53) take the
  same families. Sprint 31's W and T are no size; L was 8 × 3.
- **Every row is a fixed 7rem** (`grid-auto-rows: 7rem` from 1000 px):
  no row grows with its content, so every widget is exactly its tile, its
  rows' tracks and the gaps between them. A widget shows what fits its
  tile: its body (`.widget__wide`) gives way and is cut at the tile's
  edge, the head and the footer stay; out of the edit mode the tile cuts
  (`overflow: hidden`), in it the step's note may stand under the tile.
  The width walk asserts it at 1200 px, in Inter and in DejaVu Sans, for
  every widget of the template on the review seed, none excepted; it
  replaces the height budget of 2026-11-21, which only a row that grew
  needed. Each kind's own layout per family is Lane L's (plan L1 to L3).
- **The compact class sets the families as a phone's home screen**: two
  S side by side, M, L and XL the full width, in the reading order (an S
  after a wider size starts its row); in half the width a row's name and
  figure stand one under the other and the total's figure is 20 px, its
  currency free to go under it, so no figure is cut. *Replaced by the amendment of 2026-12-11:
  under a 600 px window one column; the grid of two units pairs two S
  that follow one another, and a lone S takes both units.*
- **A layout stored on Sprint 31's grid is read** as S → S, W → M, M → L,
  T → L and L → XL with its rows doubled, a size its kind no longer takes
  as the nearest it does, and arranged by the edit mode's rule
  (`Portfolixir.Dashboards.Grid`); every read reads it so, and its next
  save stores it so. The template „Überblick“ is that reading of
  Sprint 31's, board 09's arrangement.

### Each size shows more of the same, never something else *(replaced by the amendment of 2026-12-03: one content per size, its table at the end of this file)*

S one figure, M the figure with two or three companions, L the figure
with its course, XL the figure, its course and a breakdown. **A size that
adds nothing readable is not offered.** Read against it in Sprint 32:

- **Gesamtwert** S, M and L (board 01 ④): S the total, its change over
  the period and a line; M the total, the period's TTWROR and its result
  side by side, no chart; L the total, its change and the value's course
  over the period. Sprint 31's strip of four answers at its M (TTWROR with
  IRR, cash quote, last booking, newest quote) is gone from the wide form:
  it was a second widget in this one's frame.
- **Crashes im Vergleich** L only: Sprint 31's L showed what its M did,
  with space (board 07 ①, finding 6).
- **Allokation und Drift** L only: Sprint 31's M and T both read as L; T
  was M, only narrower (finding 6).
- **Bitcoin-Zyklus** keeps XL, Sprint 31's L, which today shows what L
  does: plan L3 draws the cycle chart in it this sprint. Every other kind
  keeps the families its sizes read as (Datenqualität and Abseits des
  Ziels S and L, the count and the list; Wertentwicklung S, L, XL;
  Tops und Flops S, L; Snapshots S, M; Fällig S; Verkaufsrückblick L).

## Amendment 2026-11-26 — The widget anatomy and the one surface *(Sprint 32 L1, FR-60, idea I62; planning boards `mockups/ux-design-2026-11-25-sprint32/07` ② and `10` D, the owner's pick „Eine Fläche“; plan D-12, D-14)*

This replaces, in the amendment of 2026-11-21, the frame's card (1 px
border, {rounded.lg}, the small shadow, padding {spacing.3}
{spacing.4}), the wide form's head with the period tag under the title
(DS3) and „ohne Zeitraum“ in the edit mode; in the amendment of
2026-11-25, the tile sizes at 1200 px. The rest of both stands. Each
kind moves onto the components below in plan L2; until then a kind
still draws its own body with the pieces it had.

### One surface, in every class *(tokens in `:root`)*

| Token | Value | What it sets |
|---|---|---|
| `--surface-radius` | 16 px | the one frame's corner |
| `--surface-hairline` | 1 px | the frame's border and the line between two widgets |
| `--widget-pad-y`, `--widget-pad-x` | 16 px, 18 px | inside every widget |
| `--widget-figure-s`, `-m`, `-secondary` | 28, 34, 24 px | the headline figure's three sizes |

- **The grid is the surface** (`.dashboard-grid`): one 1 px
  {colors.border} frame with the 16 px corner, {colors.bg-elevated}
  behind every widget; the widgets stand one hairline apart (`gap`, and in
  the medium class's two columns `column-gap` and each widget's foot),
  never a gap. Separate cards with gaps stay for the native widgets (I53).
- **A widget is no card**: no border, no corner, no shadow, no background
  of its own; it draws the hairline round itself (a 1 px spread in
  {colors.border}), so two neighbours share one line and a cell no widget
  holds is the surface. The frame clips the corners of the widgets in its
  own; while a disclosure is open (⋯, ⓘ, „+n weitere“) or in the edit
  mode, where a step's note stands under its widget, it lets them out.
- **At 1200 px, the sidebar open**, the tiles are S 230 × 225, M 461 ×
  225, L 461 × 451, XL 923 × 451 px: the tracks and one hairline between
  them.
- **The compact class** is the same surface: two S side by side, every
  other size the full width, a hairline between the compact forms.
  *Replaced by the amendment of 2026-12-11: a hairline between the tiles' one forms; two
  S share a row only in the grid of two units.*
- **The edit mode** draws each widget's dashed {colors.accent} outline
  1.5 px inside its cell (offset −3 px), and its controls inside it: the
  handle at the cell's top, in the 16 px above the title (24 px tall with
  a coarse pointer); × where ⋯ stood; the size switch at the foot's right
  end. The column guides show through the widgets.

### The anatomy *(`PortfolixirWeb.Dashboard.Widget`, board 07 ②)*

1. **The head** (`Widget.frame/1`): the title (its tooltip holds it
   whole), its ⓘ, the period mark, the widget's own switch (the frame's
   `:switch` slot) and ⋯. **In the wide grid one line**: the title gives
   way first, cut with an ellipsis where its tile is too narrow, as the
   board draws it; the rest keeps its width. **In the compact forms**
   (compact and medium class, 44 px targets) the title is never cut:
   where the line does not hold it, the ⓘ, the mark and ⋯ follow under
   it, and the switch takes the line under the head (board 07's phone);
   an S in the compact class sets its title whole on the first line.
   *Replaced by the amendment of 2026-12-11 where this item and items 3 to 5 say „the
   compact forms“ of a sized tile: they hold for its one form in both
   narrow classes.*
   *Amended by the amendment of 2026-12-16: „Vergrößern“ stands before
   ⋯ (at the full size „Verkleinern“), or is ⋯'s first entry where the
   head has no room.*
2. **The period mark** (`span.widget__period`): the period alone, „1J“,
   outlined, 12 px, padding 0 6 px; pinned „Max“ after the drawn pin
   (`.widget__period-pin`, 12 px, 3 px before the period; Sprint 41 K1) in
   {colors.accent} on {colors.accent-soft}; „→ Quartal“ after it where the
   kind reads its nearest window. The words „folgt ·“ and „eigener:“ are
   visually hidden, read by a screen reader and in the mark's tooltip, so
   the mark's text is the tag's as before. **A kind without a period draws
   no mark**, in the edit mode too (board 07 ②: „ohne Zeitraum“
   entfällt); its ⋯ menu says it.
3. **The headline figure** (`Widget.figure/1`): a 13 px muted label over
   the figure; the figure 28 px at S, 34 px as the hero of M and up, 24 px
   for a secondary figure (`size: :s | :m | :secondary`; in the compact
   forms 28, 30 and 22 px), weight 760, tabular, one line, never cut; its
   unit 15 px muted after it; a 13 px muted line under it. **Colour only
   for a plus or a minus** (`sign`: a Decimal or `:positive`/`:negative`).
   No card inside the card, no colour strip in the widget.
4. **The list row** (`Widget.row/1`), as the sales review draws it: the
   name at the left on one line, cut with an ellipsis and whole in its
   tooltip (`title`; a row without one, a sentence, wraps instead); the
   figure at the right, never cut or broken, a muted second line under
   each; rows at least 44 px in the compact forms; in half a phone's width
   the figure goes under the name.
5. **The bar under comparable figures** (`Widget.bar/1`, or a row's
   `bar_value` and `bar_largest`): the contribution table's track, 6 px,
   centre 0 marked, a plus to the right in {colors.positive}, a minus to
   the left in {colors.danger}, **the largest listed fills 45 %**;
   aria-hidden, the figure carries sign and colour. **Kept in the compact
   forms**, where `.drift-bar` gives way under 560 px. *Amended by the
   amendment of 2026-12-09 (rule 6): one zero mark across the track, the
   fill's free end round, its colours `--chart-gain` and `--chart-loss`.*
6. **The warning line** (`Widget.warning/1`, the frame's `:warning`
   slot): one line in the footer, „⚠ 3 nicht in der Summe“ and a link
   named for where it is explained, 13 px in {colors.warning}; never a
   box. A data note a kind still draws inside its widget is drawn as a
   line, its glyph, word and colour kept and its frame and fill gone,
   until the kind moves it into the footer (L2).
7. **The footer, one line**: the scope at the left, cut with an ellipsis
   where it must; one link at the right, named for its target and whole.
   *Replaced by the amendment of 2026-12-16: a link at the right only where it leads to a
   form or a worklist, named for what is done there.*
8. **The size rule** of the amendment of 2026-11-25 stands.

### Measured *(test/browser/widget_anatomy_test.exs)*

A dashboard of every kind in every grid size it takes, on the review
seed, at 1200, 834 and 393 px, in Inter and in DejaVu Sans: the head as
above, no headline or row figure cut sideways, no data note framed or
filled as a box, the surface's frame and corner, no widget with a card
border, corner or shadow, at 1200 px neighbours 1 px apart; in the edit
mode each outline dashed and the handle, × and size switch inside the
cell. The walk's attack case draws each break and sees it named.

## Amendment 2026-11-26 — Every kind on the anatomy, each filling its tiles *(Sprint 32 L2 and L3, FR-60, idea I62; planning boards `mockups/ux-design-2026-11-25-sprint32/07` ① findings 1 to 10 and ③, `09` ② ③; plan D-12, D-13)*

The amendment before this one drew the anatomy; this one sets every
registered kind on it. In the amendment of 2026-11-21 it replaces the
footer's link wordings and the wide head's title rule; the rest stands.

### The frame's two new slots *(`PortfolixirWeb.Dashboard.Widget.frame/1`)*

- **`:foot`**: a line the kind draws itself at the footer's top — what a
  figure leaves out, its status region with it. A data note there is one
  line: its glyph and colour, its severity word for a screen reader only,
  the text cut with an ellipsis and „mehr“ unfolding it, the link at its
  end. A `:foot` with nothing in it takes no room.
- **`:scope`**: the footer's scope drawn by the kind (a plan line, a
  short basis), in place of `scope_label`. The scope grows into the line's
  room and is cut with an ellipsis; the link stays whole (in the edit
  mode, beside the size switch, the link is cut too, never wrapped).

### Kind by kind *(board 07 ①: the finding fixed)*

| Kind | What changed |
|---|---|
| **Gesamtwert** | S and L the anatomy's figure (28 px; the 34 px hero), no value card inside the widget (4, 5); what the total leaves out is the footer's first line at every size, the full note at L cut to one line, „mehr“ unfolding it (3); one footer, „In Vermögen →“ at every size (7). *Replaced by the amendment of 2026-12-16: no foot link; the figure opens Wealth.* |
| **Datenqualität** | L the list of S: a row a finding with its severity dot (its word for a screen reader), its counted sentence the link, what it does to the total on a muted line under it; no red paragraph (3); the severities in words at the head's end, „3 Probleme · 1 Achtung“, the most severe first, notes said by their rows alone. S's „+2 weitere“ is the list's last line. „Wertpapiere prüfen →“ at every size (7). |
| **Fällig** | S's short basis is the footer's scope, so its two dated rows fit the tile. |
| **Abseits des Ziels** | the rule („±5 pp oder mehr …“) behind ⓘ, the body's one line the view and the plan (2); S's count the anatomy's figure, the line under it at the body's gap (5). |
| **Wertentwicklung** | S titled „Rendite“, the figure it draws, so its title stays whole on an S head; S and L the anatomy's figure (5); XL's legend beside the stack, within the tile (09 ②). |
| **Tops und Flops** | the basis behind ⓘ (2); the switch „Kursrendite · Beitrag“ in the head, small (9); the bar under every row of both rankings and both halves, scaled to its ranking's largest (10); S one list of four — the two highest and the two lowest price returns, each with its bar, no switch (6, L3). |
| **Snapshots** | the date the anatomy's figure, 28 px at S, the hero at M (5). |
| **Allokation und Drift** | „≈ zum Soll“ a fifth column of the table, the deeper levels' amounts on the line under it with „nur Anzeige, kein Auftrag“ (ADR-0023; 8); the plan the footer's scope (2). |
| **Crashes im Vergleich** | the switch „Im Depot · Katalog“ in the head (9); a row a window, its dates on one line, the lowest security cut to one line. |
| **Bitcoin-Zyklus** | „… keine Prognose“ behind ⓘ only (2); XL draws the security's chart on the range „Zyklus“, the whole tile wide, its bands labelled; the compact forms keep the card (L3). *Replaced by the amendment of 2026-12-09.* |
| **Verkaufsrückblick** | the basis behind ⓘ (2); what it leaves out the footer's first line (3). |
| **Crash-Chart** | the title the kind's alone, the benchmark a line under it (1); the plot fills the tile (L3). |
| **Erholer nach Crashes** | the switch in the head (9); a bar under every row, scaled to its list's largest; XL three lists side by side (L3). *Replaced by the amendment of 2026-12-11: a column per window that has an answer.* |

### The period mark on the wide head

Where a kind reads another window than the dashboard's period („1W →
Woche“), the arrow and the window yield on the wide grid's head, so the
title keeps its room; they stay for a screen reader, in the mark's
tooltip, and the ⓘ names the window. The compact forms draw them.
*Replaced by the amendment of 2026-12-11: under a 720 px dashboard every tile's head draws
them; a sized tile draws no compact form.*

### A fixed tile shows what fits *(L3; test/browser/widget_anatomy_test.exs)*

The walk adds two rules at 1200 px: **no title cut** — each kind's title
fits its smallest tile on the head's line (14 px on an S tile, its mark
4 px inside) — and **no row cut**: a row of a widget's body or footer is
drawn whole or not at all, never sliced by the tile's edge. Each has its
attack case. A body's parts stand at its top at their own height (a table
never stretches its rows to the tile).

## Amendment 2026-11-26 — The size „Zeile“ and the section widget *(Sprint 32 S2 and W1 to W4, FR-60, idea I57; ADR-0062's amendment of 2026-11-25, point 3; planning board `mockups/ux-design-2026-11-25-sprint32/02` ① ③; plan D-7)*

The families above are tiles of a fixed height. One size is not: **„Zeile“
(`row`)**, the size of a **section widget** — a widget that draws one
section of today's screens as the screen draws it, from the read that
section reads, by the code the screen draws it with.

### The size „Zeile“ *(`Portfolixir.Dashboards.Widgets`, `PortfolixirWeb.Dashboard.Widget.grid_rows/1`)*

- **The full width, as tall as its content.** In the stored grid it is
  12 columns by 1 row, so validation, the arrangement and the API treat it
  as any item; on the screen the grid's row template names its row
  `auto` and every other row 7rem, so the widget is as tall as what it
  holds and every row after it starts below it. Nothing inside it is cut
  and it leaves no blank band (test/browser/dashboard_row_test.exs).
- **Its compact form is the section's own narrow layout** — the rows a
  phone list draws under 560 px, a table's two-line rows —, never the wide
  form squeezed.
  *Replaced by the amendment of 2026-12-16: a section draws its one form in every class, a
  table in a tile under 440 px as rows.*
- **Which kinds take it**: the section widgets of the starters
  („Bestände“, „Allokation & Ziele“, „Snapshots“, „Risiko“), each also in a
  family where it has something readable to show there (the size rule
  above: S one figure, M with its companions, L and XL its list), and
  „Verkaufsrückblick“. The catalogue shows „Zeile“ beside the families.

### The section widget *(lib/portfolixir_web/live/dashboard/widgets/)*

- **One module draws the section on the screen and on a dashboard.** The
  section's rendering and its read live in the widget's module; the
  screen renders the same component, so a change reaches both and a
  figure cannot drift between them. The screen keeps its own state (the
  address, its handlers); a dashboard keeps a widget's passing choices —
  a series, a level, a column set opened, a snapshot picked — for the
  page's life only, never in the layout.
- **The anatomy holds** (the amendment above): the head on one line with
  the section's own switches in its switch slot, the figures in the
  anatomy's sizes, a warning as a footer line, the footer's „Ganze
  Ansicht →“ to the screen. A board's own drawing may replace the
  screen's where the owner picked one — „Kennzahlen“ is board 06's
  variant A, the bridge Anfang + Nettoflüsse + Ergebnis = heute adding up
  to the cent or showing its gap.
  *Replaced by the amendment of 2026-12-16 for the footer's „Ganze Ansicht →“: a section's
  foot leads to no other screen; a link stays where it leads to a form.*
- **Write forms stay on their pages**, linked from the widget (ADR-0022's
  amendment of 2026-11-21, point 3): a snapshot is made on Snapshots, a
  rule on Risiko, an exchange rate synced on Wealth.
- **Measured**: every kind in every size it takes, „Zeile“ included, by the
  anatomy walk (test/browser/widget_anatomy_test.exs, split across
  dashboards at the layout's 40 items); each starter against its tab by
  its own walk (`holdings_starter_test.exs` and the others).

## Amendment 2026-12-03 — One content per size, a row's shared lines, left out and never cut, a dashboard renamed and deleted *(Sprint 34 G1, G2, C1 to C5, E1, E2 and D1, FR-60, idea I63, #1567; ADR-0062's amendment of 2026-12-03, points 1 to 5; boards 02, 03 A, 04 and 05 of `mockups/ux-design-2026-12-03-sprint33-i63/` and board 01 A of `mockups/ux-design-2026-12-03-sprint34/`; plan D-1, D-6)*

The I63 boards' README carried the content table until the sprint built
it; this amendment takes it over, with what the build draws where the two
differ. **It replaces**, in the amendments above:

- of 2026-11-25, „Each size shows more of the same, never something else“
  (point 3 of ADR-0062's amendment of 2026-11-25), and the sentence that
  a fixed tile's body „gives way and is cut at the tile's edge“: a size
  is now one content, its table below, and what does not fit is left out
  whole;
- of 2026-11-26, the anatomy's title „cut with an ellipsis where its tile
  is too narrow“ (since ADR-0062's amendment of 2026-12-02, point 4, a
  title wraps), the footer's scope „cut with an ellipsis where it must“,
  the `:foot` line „cut with an ellipsis and „mehr“ unfolding it“, and in
  „Kind by kind“ the S's of „Datenqualität“ („+2 weitere“ as a list's last
  line), „Fällig“ (two dated rows) and „Tops und Flops“ (a list of four),
  and „Gesamtwert“ L's note cut to one line;
- of 2026-11-21, „The widgets the closing act reshaped for their row“,
  whose S's are the table's S now.

Point 5 of ADR-0062's amendment of 2026-12-02 (an S draws its short form
on the narrower grid, a dashboard 720 to 900 px wide) was never written
here; its rule is generalised below from the narrower grid to every
width. That amendment's width classes stand: the grid is drawn once the
dashboard itself is 720 px wide, its rows grow with their head up to a
900 px dashboard and are a fixed 7rem from there, and narrower the
widgets stand in two columns from a 600 px window and in one column
under it. *Replaced by the amendment of 2026-12-11: from a 600 px window the grid of two
units, each sized tile in its one form.*

### The slots *(`PortfolixirWeb.Dashboard.Widget`: `frame/1`, `short/1`, `companions/1`; `data-slot`)*

Every tile fills the same six slots, in this order, each part marked
with its `data-slot`:

| Slot | `data-slot` | What it holds |
|---|---|---|
| ① the title line | `title` | the head: the title (it wraps, never cut), its ⓘ, the period mark, the widget's own switch, ⋯ |
| ② the figure | `figure` | the headline figure (`Widget.figure/1`), with its unit |
| ③ its line | `line` | one muted line under the figure: its basis, its name, its date |
| ④ the companions | `companions` | the course in miniature, one companion, or at M two or three companions side by side (`Widget.companions/1`: a 13 px label over each figure) |
| ⑤ the body | `body` | the course or a list; a part with no slot counts as body |
| ⑥ the footer | `footer` | a warning line, the scope at the left, one link at the right |

A size fills the slots its row in the table names and leaves the others
empty; an empty slot takes no room. An S draws ② to ④ in the frame's
shared part (`Widget.short/1`), once, at every width; an M draws the same
slots and, under them in ⑤, a short list (`.widget-mlist`). An S draws
no list.

### A row's tiles share their lines *(board 03 A; Sprint 34 G1; `Widget.grid_rows/1`)*

- **Each 7rem unit row carries six named tracks**: `[unit]` title,
  figure, line, companions, rest, foot. The head and the foot are
  `minmax(min-content, 0px)`, the rest takes what is left. A tile that is
  no „Zeile“ is a CSS **subgrid** over the tracks of the rows it spans,
  and each part stands in its track by its `data-slot`; a wide form whose
  parts carry slots is a subgrid over the same tracks.
- So **the tiles that start on one row share their title, figure and
  line**, and **the tiles that end on one row share their footer**, also
  where a title wraps, in Inter and in DejaVu Sans, and with a warning
  line in a footer: the footer fills its unit's foot, its hairline at the
  foot's top and its words at its bottom.
- **A body does not size the tracks** (`contain: size`). On the narrower
  grid (a dashboard 720 to 900 px wide) the bodies are uncontained
  (`--grid-body-contain: none`) and a row grows with its head.
- **„Zeile“ keeps its content's height**: it is no subgrid, and its row
  is the grid's `auto` track. **Under 720 px of dashboard there is no
  grid**: each tile places its own slots in the same order, one under
  the other, an S and an M as on the grid, an L and an XL in the kind's
  compact form where it has one. *Replaced by the amendment of 2026-12-11: an L and an XL
  draw their one form, laid out by board 02's rules.*
- **Measured** by `test/browser/dashboard_lines.js` on the review seed's
  fresh „Überblick“, „Rücksetzer“ and its stored test dashboards, at
  1200, 834 and 760 px, in Inter and DejaVu Sans: the title, figure and
  line tops of the tiles that start on a row, and the footer tops of the
  tiles that end on one, within 1 px; every S and every M 224 px tall at
  1200 px. Its attack mode moves a footer and a title by 6 px and sees
  each named.

### Left out, never cut *(board 05; Sprint 34 G2)*

- **Only a name may end in „…“**: a security's, a crash window's, a
  benchmark's, a depot's, a snapshot's, a category's. Such a part is
  marked `data-name-slot`, and its tooltip or its link holds it whole.
  A figure, a title, a link, a footer or a warning never ends in „…“, is
  never clamped and never cut at its box's edge.
- **What does not fit is left out whole**, in this order:
  1. the footer's scope: it stands on one line beside the link that
     wraps into a hidden second line, so it is whole or gone (its label
     whole in the tooltip); on a phone it wraps;
  2. a companion with no room beside the others wraps under them whole,
     or is gone with its line;
  3. a list's last rows: a list in an M's body wraps into a hidden
     column, a row at a time, and the tile never grows; the sale review
     gives way a trade at a time;
  4. a table's last column, by container query: „Allokation und Drift“
     leaves out „≈ zum Soll“ under a 340 px body, its amounts behind
     „Ziele bearbeiten →“.
- **A warning or a note wraps between its words** beside its glyph; in a
  widget the NoteClamp hook draws no „mehr“. Where a footer has room for
  one line only, the warning says itself in brief (the glyph and a few
  words, `aria-hidden`), each reason's count in the line's tooltip and
  the whole note in a `.visually-hidden` block for a screen reader:
  „Gesamtwert“ at S and M („Nicht alles enthalten“) and
  „Verkaufsrückblick“ at L („⚠ 2 Verkäufe fehlen bei den Trades“). „Gesamtwert“
  at L and „Verkaufsrückblick“ as „Zeile“ draw the whole note. *Replaced by the amendment of 2026-12-09
  for „Gesamtwert“ L, which says its note in brief as S and M do.*
- **Measured** by the same walk, at 1200, 834, 760 and 393 px, in Inter
  and DejaVu Sans, „Zeile“ included: a text outside a name slot that is
  cut at its box's edge, held by an active ellipsis or a line clamp, or
  ends in „…“ fails it. Its attack holds an S's line to 3rem and sees it
  named, and cuts a name slot and sees it pass.

### The content table *(board 02; ADR-0062's amendment of 2026-12-03, point 1; `Portfolixir.Dashboards.Widgets`)*

The sizes are the registry's; `full` (a page of its own) is left out.
The cells say what the build draws; every figure is the kind's own read
(ADR-0062, Ladder). h the title line, f the figure, l its line, c the
companions or the course in miniature, b the course or a list, ft the
footer. **S is the short form at every width**: a figure, its line, the
miniature course or one companion, and one link; no list. **„Zeile“** is
the section as its screen draws it, its own narrow layout on a phone.
*Replaced by the amendment of 2026-12-16: `full` is the full size, opened in place in the
form `Widgets.full_form/1` names, and „Zeile“ draws its one form on a
phone too, its tables as rows.*

| Kind (`key`) | Sizes | S | M | L | XL |
|---|---|---|---|---|---|
| Gesamtwert (`total_value`) | S · M · L | f the total and its currency (24 px) · l the period's TTWROR · c the value's course in miniature · ft what the total leaves out in brief, „In Vermögen →“ | f, l as S · c the period's result, its IRR (under a year the period's MWR), the cash quote · ft as S | the total, its change and the value's course over the period · ft the whole note with its names, „In Vermögen →“ *(Replaced by the amendment of 2026-12-09.)* | — |
| Datenqualität (`data_quality`) | S · M · L | f the count of open points · l the most severe finding's short line, linked to its list · ft „Wertpapiere prüfen →“ | f as S · l the counts by severity („2 Probleme · 1 Achtung · 2 Hinweise“) · b the three most severe as counted lines, each linked · ft as S | h the severities in words · b every finding with its sentence, what it does to the total under it · ft as S | — |
| Fällig (`due`) | S · M | f the next date · l its security (a name slot) · ft „+n weitere“, or the short basis | f as S · l its security and kind of event · b the next three dates with their securities · ft as S | — | — |
| Abseits des Ziels (`off_target`) | S · M · L | f the count of categories · l „außerhalb ±5 pp“ · ft „In Vermögen →“ | f as S · l the threshold and the plan · b the three largest drifts in pp, worst by money first · ft as S | l the view, the plan and the tree · b every category with its drift as a bar and in money · ft as S | — |
| Wertentwicklung (`performance`) | S · L · XL · Zeile | headed „Rendite“ · f the period's TTWROR · l its basis · c the course in miniature · ft „Ganze Ansicht →“ | — | f the TTWROR and the end value · b the value's course with its lowest and highest value *(Replaced by the amendment of 2026-12-09.)* | headed „Wertentwicklung nach Kategorien“ · b the course stacked by category with its legend *(Replaced by the amendment of 2026-12-09.)* |
| Tops und Flops (`movers`) | S · M · L | f the highest price return · l its name · c the lowest as one row · ft „In Vermögen →“ | no figure: b from the figure's track, the three highest and the three lowest price returns with their bars | h the switch „Kursrendite · Beitrag“ · b the highest and the lowest, four a half with their bars, „+n weitere“ *(Replaced by the amendment of 2026-12-09.)* | — |
| Snapshots (`snapshots`) | S · M | f the real TTWROR since the latest snapshot · l its date and how many · c the course in miniature · ft „Vergleichen →“ | f the same, 34 px · l „seitdem“, the date and the snapshot's name · c the frozen holdings' return, the trading costs since, the securities left out | — | — |
| Allokation und Drift (`allocation_drift`) | L | — | — | no figure: b the top level's table, Ist, Soll, Drift with its bar, „≈ zum Soll“ · ft the plan, „Ziele bearbeiten →“ *(Replaced by the amendment of 2026-12-09.)* | — |
| Crashes im Vergleich (`crashes`) | L | — | — | h the switch „Im Depot · Katalog“ · b the windows' table: name and dates, the benchmark's fall, the lowest return with its name, „Erholt“ · ft the benchmark, „Alle Fenster →“ *(Replaced by the amendment of 2026-12-09.)* | — |
| Bitcoin-Zyklus (`bitcoin_cycle`) | L · XL | — | — | b the card „‹Name›-Zyklus“ per security with the cycle view · ft „Ganze Ansicht →“ *(Replaced by the amendment of 2026-12-09.)* | L, and the first security's chart on the range „Zyklus“ with its bands *(Replaced by the amendment of 2026-12-09.)* |
| Verkaufsrückblick (`sale_review`) | L · Zeile | — | — | no figure: b the five newest closed trades · ft the warning in brief, „Alle Trades →“ | — |
| Abstand zum Hoch (`distance_to_high`) | L · XL | — | — | no figure: b five held securities by their distance to the 52-week high, with the largest drawdown · ft „Wertpapiere →“ *(Replaced by the amendment of 2026-12-11.)* | eight rows |
| Crash-Chart (`crash_chart`) | L · XL | — | — | l the benchmark and its date · b the closes with the windows shaded and named, the first, lowest, highest and last close under them · ft „Alle Fenster →“ *(Replaced by the amendment of 2026-12-09.)* | as L, the full width *(Replaced by the amendment of 2026-12-09.)* |
| Erholer nach Crashes (`rebounders`) | L · XL | — | — | h the switch „Im Depot · Katalog“ · b the last three ended windows side by side, three rebounders each with their bars · ft „Alle Fenster →“ *(Replaced by the amendment of 2026-12-11.)* | five each *(Replaced by the amendment of 2026-12-11.)* |
| Kennzahlen des Portfolios (`key_figures`) | M · Zeile | — | the volatility, the maximum drawdown and the risk-adjusted return side by side · ft „Ganze Ansicht →“ *(Replaced by the amendment of 2026-12-11.)* | — | — |
| Klumpenrisiko (`concentration`) | S · Zeile | f the HHI · l its band · c the band's track · ft „Ganze Ansicht →“ | — | — | — |
| Kennzahlen (`wealth_key_figures`) | S · M · Zeile | f the total incl. cash · l its split into securities and cash · ft „Ganze Ansicht →“ | f as S · l the split in words · c the period's result, TTWROR and IRR | — | — |
| Beitrag je Position (`contribution`) | L · XL · Zeile | — | — | no figure: b the five largest contributions with their bars · ft „Ganze Ansicht →“ *(Replaced by the amendment of 2026-12-09.)* | the eight largest in two columns of four, each with its start and end value |
| Verrechnungskonten (`cash_accounts`) | S · Zeile | headed „Cash“ · f the view's cash · l how many accounts and the cash quote · ft „Ganze Ansicht →“ | — | — | — |

*Replaced by the amendment of 2026-12-16 in every footer cell above that names „Ganze
Ansicht →“, „In Vermögen →“, „Alle Fenster →“, „Alle Trades →“ or
„Wertpapiere →“: no foot leads to another screen; „Vergrößern“ shows
the full size in place.*

The kinds drawn only at „Zeile“, each the section of its screen:

| Kind (`key`) | Sizes |
|---|---|
| Kennzahlen-Zeile (`summary_line`) | Zeile |
| Allokation (`allocation`) | Zeile |
| Vergleich gegen einen Snapshot (`snapshot_comparison`) | Zeile |
| Snapshot-Liste (`snapshot_list`) | Zeile |
| Eigene Regeln (`own_rules`) | Zeile |
| Crashes (`crash_section`) | Zeile |
| Größte Einzelpositionen (`top_holdings`) | Zeile |
| Anlageklassen-Obergrenzen (`asset_class_limits`) | Zeile |
| Datenhinweise (`data_notes`) | Zeile |
| Positionen (`positions`) | Zeile |

**Where the build differs from board 02**, each the next widget pass's
(the Sprint 34 plan, D-2 and „Why this cut“; ADR-0062's amendment of
2026-12-03, point 7):

- **Not built yet:** Gesamtwert L's companions (the M's three) and its
  course's axis; Wertentwicklung L's companions (lowest, highest, IRR);
  Tops und Flops L's five and five with a line for what is left out (it
  draws four a half and „+n weitere“); Crashes im Vergleich L's figure,
  line and companions over its table; Bitcoin-Zyklus L's figure, line and
  companions over its card; Beitrag je Position L's figure and line (the
  period's result and its basis) over its list; Crash-Chart's first,
  lowest and highest close as companions; Kennzahlen des Portfolios M's
  volatility as the figure with its basis on the line (it draws the
  three figures side by side in its body). *Replaced by the amendment of
  2026-12-09: Sprint 38 built every item of this list but „Kennzahlen des
  Portfolios“ M, which Sprint 39 takes; „Wertentwicklung“ L's companions
  are board 03's (the IRR, the net inflows, the end value).*
- **„Kennzahlen“ overlaps „Gesamtwert“** at S and M; recorded, not
  changed (removing a size needs a migration of stored items).

### The template „Überblick“ *(board 04; Sprint 34 C5)*

The first row is „Gesamtwert“ M (column 1) with „Datenqualität“ S
(column 7) and „Abseits des Ziels“ S (column 10); then „Wertentwicklung“
XL, „Allokation und Drift“ L beside „Tops und Flops“ L, „Crashes im
Vergleich“ L beside „Bitcoin-Zyklus“ L, and „Verkaufsrückblick“ L
(row 15) beside „Fällig“ M over „Snapshots“ M, so no cell stays empty. A
copy stored before is not migrated; the gallery, „Anpassen“ and the
API's `template:overview` give this layout. „Rücksetzer“ keeps its
layout.

### The edit bar: the name field and „Dashboard löschen …“ *(board 01 A of `mockups/ux-design-2026-12-03-sprint34/`; Sprint 34 E1, E2; `app.css` between `S34 E begin` and `S34 E end`)*

In the edit mode of a stored dashboard the bar's actions take a line of
their own, in this order: „Bearbeitungsmodus“ (the mode's label), the field
„Name“, „Widget hinzufügen“, „Zurücksetzen“, „Fertig“ and, last, at the
line's end, „Dashboard löschen …“. A template has no edit mode, so
neither control.

- **„Name“ ①** (`form#dashboard-edit-name-form.dashboard-edit-name`): a
  13 px muted label tied to its input, the input 16 rem wide at most,
  1 px {colors.border-strong}, 0.5 rem corner, prefilled with the name
  the screens show (`Dashboards.display_name/1`). „Fertig“, or Enter in
  the field, stores the name and the layout in one write
  (`Dashboards.replace_dashboard/3`, the lock_version the edit read), one
  journal entry; an untouched name sends the stored one, so an unrenamed
  starter stays unrenamed. „Zurücksetzen“ restores the name with the
  layout. The name's rules are the API's: **1 to 60 characters**,
  trimmed, no control characters. A refused name is said **at the
  field**: the input `aria-invalid` with a {colors.danger} border, the
  sentence under it (`p.field-error`, `role="alert"`, tied by
  `aria-describedby`), the focus on the field; nothing is stored. Where
  the dashboard was changed elsewhere, the stale path stays as it was and
  a typed name survives it. After the save the top bar's title and the
  dashboard menu show the new name.
- **„Dashboard löschen …“ ②**: the bar's last button, `.button-danger`,
  pushed to the line's end. It opens the app's delete dialog
  (`PortfolixirWeb.DeletePreviewDialog`, the kind `:dashboard`), the
  dialog a view's, a classification's and a category's delete use: its
  subject box names the dashboard, its count of widgets and, where the
  copy recorded one, its template („Start-Dashboard „Snapshots““,
  „Vorlage „…““). It reads the dry run (`DELETE
  /api/v1/dashboards/:id?dry_run=true`) and says „Sonst wird nichts mit
  gelöscht.“, what stays („Die Widgets lesen nur: Buchungen, Kurse,
  Ansichten, Snapshots und gespeicherte Zeiträume bleiben.“), for a
  starter „Ein gelöschtes Start-Dashboard kommt nicht von selbst wieder;
  „Neues Dashboard“ legt es aus der Galerie neu an.“, and the journal's
  line („Das Audit-Journal hält jede Löschung mit allen Werten fest; …“).
  „Abbrechen“ has the focus; Esc and „Abbrechen“ return it to the
  button. The delete is held to the dry run's answer and to the
  lock_version the dialog read: a rename or a save since deletes
  nothing, and the dialog shows the dashboard as stored with the
  note that the delete's answer changed. Afterwards the page opens the menu's first dashboard,
  or `/` (the template „Überblick“) when none is left. A deleted starter
  stays deleted: its seed record keeps the boot from storing it again.
- **At 390 px** (under 600 px) the field takes the bar's line, the
  buttons wrap under it, the delete after „Fertig“, every target 44 px
  high. Measured by `test/browser/dashboard_edit.js` in its „bar“ mode at
  393 and 1200 px, with its „bar-attack“ mode.

## Amendment 2026-12-04 — The import preview: what the confirm books *(Sprint 35 P3; the security triage of 2026-11-11, N-03's second half and its D-3, #1491, #1534; board `mockups/ux-design-2026-12-04-sprint35/01`, variant A, adopted by the owner's silence; `app.css` under „Imports: what the confirm books“)*

The chips „Anzahl nach Art“ are gone. They counted every entry of the
file, the already-imported ones included, so a sum beside them would have
stated more than the confirm books. In their place, under the summary
cards, the preview says what the confirm books.

### The table „Was die Bestätigung bucht“ ②

- **Placement:** an `h3` „Was die Bestätigung bucht“, then a
  `.data-table` in its own `.data-table-wrapper.import-books`, then the
  basis line. The wrapper is a labelled region (`role="region"`,
  `aria-labelledby` the heading, `tabindex="0"`, so a keyboard reaches
  its scroller).
- **Columns:** Art · Anzahl · Summe · Größter Betrag. The three figure
  columns are `.num`: right-aligned, tabular figures, never wrapped.
- **One row per kind and currency.** Amounts are never added across
  currencies. The kinds come in a fixed order: Kauf, Verkauf, Dividende,
  Einlage, Entnahme, Zinsen, Gebühren, Steuern, Steuererstattung,
  Umbuchung, then the share-only kinds. Within a kind the currencies are
  in alphabetical order.
- **The figures:** Summe is the sum of the cash the bookings move.
  Größter Betrag is the single booking with the largest absolute amount.
  Both are signed as the booking moves its account, with `+` or `-` and
  the currency code (`Format.signed_decimal`, two places). A transfer
  reads as its sending leg. A kind that moves no cash (a delivery, a
  security transfer) has its count and a dash in both figure columns.
- **No sign colour.** A buy's minus is cash leaving the account, not a
  loss, so the figures stay in the text colour. This is an exception to
  "Sign colour holds in every data table" for a table of cash
  movements.
- **The currency-repeat row** (`tr.import-books__currency`) continues the
  kind above it. Its kind cell shows nothing, and the row above drops its
  foot seam, so the two read as one kind. **For a screen reader** each
  row's kind cell is the row header (`th scope="row"`), and a repeat
  row's holds the kind as visually hidden text (`.visually-hidden`). A
  screen reader therefore names the kind on every row and announces each
  figure under its row and column. The `<table>` is labelled by the
  heading (`aria-labelledby="import-books-title"`), so table navigation
  names it.
- **Banded per kind, not per row** *(Sprint 35's closing act, design lens
  D2)*: every second kind's rows carry `import-books__band` and take the
  stripe together, its currency-repeat rows included; the plain zebra is
  off in this table, since it split a kind's two currency rows into two
  bands and flipped from one kind to the next.
- **The kind column stays.** Its cells (the row headers and the head's
  first cell) are sticky at the wrapper's left edge. They are opaque on
  striped and hovered rows, and the seam is an inset shadow, as
  `.col-subject` pins the other edge. The rule is inert while the table
  fits. At 390 px the table scrolls sideways inside its frame, and the
  page does not.
- **The basis line** (`.import-books__basis`, 12 px, muted): „Nur die
  neuen Buchungen, unter der aktuellen Zuordnung. Bereits importierte,
  zurückgehaltene und interne Umbuchungen sind nicht dabei. Beträge so,
  wie sie das Konto bewegen.“ The board's „deiner Zuordnung“ addressed
  the reader, which the microcopy voice rule refuses
  (`test/invariants/microcopy_voice_test.exs`).

### The account line ①

Under each cash account's count line in the mapping, a block line
(`.mapping-count__cash`, 12 px, weight 500, muted) reads „Saldo bewegt
sich um **+1.499.467,00 EUR**“. The figure is bold, in the text colour,
and never broken. An account in two currencies lists both, separated by
„ · “. An account the confirm books nothing on has no line. **Depots get
no amount**: a quantity per security would be a second table, and a buy
at a misread price already shows in its amount.

**The figure is how today's balance read of the account moves** — the
balance the operator holds against the bank statement, which is the
board's purpose — not the sum of the new bookings' cash *(the closing act
of Sprint 35, the orchestrator's decision on the S1 finding against P3)*.
It is the account's balance (`Ledger.cash_balances/1`'s fold,
`Projection.cash_balances/1`) over its stored bookings and the ones the
confirm books on it, less the balance over the stored bookings alone,
both cut at today (`Ledger.cash_balance_move/3`). The two differ in two
cases: a set balance (ADR-0009) dated on or after a new booking absorbs
it, and a booking dated after today counts only from its date (ADR-0004,
amendment of 2026-12-03). **Where they differ**, a second block line
under the figure (`.mapping-count__why`, `data-role="mapping-cash-why"`,
12 px, weight 400, muted, dimming with the figure) says why: first the
bookings' cash, then one sentence per cause —
„Die neuen Buchungen bewegen +100,00 EUR. Davon nimmt der gesetzte Saldo
vom 01.06.2025 +100,00 EUR auf.“ and „… Davon sind +250,00 EUR nach heute
datiert und zählen erst ab ihrem Datum.“ (English: „The new bookings move
… Of that, the set balance of … absorbs … Of that, … is dated after today
and counts only from its date.“). „Gesetzter Saldo“ is the term the
Accounts page and the import correction already use. The date is in the
page's locale; the privacy mode draws the amounts as the bar and keeps
the date. Where the two agree — every first import whose rows lie up to
today — nothing extra is shown. The table above is unchanged: its sums
are the bookings' own cash.

### Where the figures come from, and their states

- **The dry run.** The figures are the dry run's own bookings (`Applier`,
  `simulated_row`; `Imports.reimport_counts/2`'s `amounts`), under the
  operator's current mapping. They are what the confirm writes: the
  table's sums are the cash of the bookings the confirm stores, per kind
  and currency, and each account line is the change of the ledger's
  balance read across the confirm, a set balance and a booking dated
  ahead included (`Portfolixir.Imports.PreviewAmountsTest`). A preview
  before the first import counts against an empty portfolio, the one the
  confirm books into.
- **Before the dry run answers** the table's place holds only the
  recomputing cue „Beträge werden gezählt · wird neu berechnet“
  (`aria-busy`). The hash layers alone state no amount.
- **While a recount runs** (the operator changed a choice), the table and
  every account line dim at once (`aria-busy`, the `.stale-value`
  treatment). After half a second the cue „vor der Wahl gezählt · wird
  neu berechnet“ stands under the table. Every account line dims, not
  only the changed row's, because another row's choice (a transfer's
  other leg) moves an account too.
- **A dry run that stopped** (an account still to decide, another change
  in flight) states no amount and says so in one muted sentence.
- **The privacy mode** hides every figure of the table and of the account
  lines as the bar. The kinds and the counts stay.
- **The done page is unchanged.**

Measured by `test/browser/import_preview_amounts.js` at 1200 and 390 px,
in Inter and in DejaVu Sans, with a 13-digit deposit, a kind in two
currencies and a long account name.

## Amendment 2026-12-05 — The plan section: the cash target is the view's, in a row of its own *(Sprint 37 L1, #1531, R-027 and R-136; ADR-0027, note of 2026-12-05; board `mockups/ux-design-2026-12-05-sprint37/01`, variant A; plan D-6; `app.css` under „The view's cash target“)*

The cash target belongs to the view, not to a tree and not to a plan
version. The plan section on Classifications used to draw it as the last
input of a plan's table, so it looked like a part of the plan: „Plan
löschen“ seemed to delete it and did not, a draft drew it locked with a
hint, and a view without a plan of this tree had no place to change it.
It now has one place, and the plan's table only counts it.

### The row „Cash-Ziel der Ansicht“

**Where.** In the section's head, directly under the heading „Soll-Plan ·
für Ansicht …“ and above the plan's versions, as a form of its own
(`#soll-view-cash-form`, `.soll-view-cash`). It is drawn in every state
of the section: with a plan, without one, on a draft and on an archived
version. **A built-in tree has no plan section and so no row**; the
figure is the same in every tree of the view, and one custom tree is
enough to reach it.

**Anatomy.** One line: the label „Cash-Ziel der Ansicht“ (weight 650,
the field's `<label>`), the number field with its unit „%“ behind it
(`.soll-view-cash__field`; the field 6rem wide, right-aligned, tabular
figures; the unit muted and `aria-hidden`, so the label carries
„ in Prozent“ / " in percent" in a `.visually-hidden` span and the field's
name says its unit, as the plan's fields take it from the column header
„Soll %“; closing act, 2026-12-05), and the row's own save
„Cash-Ziel speichern“ (`.button`, never the primary colour: the
section's one primary action stays „Plan speichern“). Under the line,
across the row, the note „Gilt für jeden Baum und jede Plan-Version
dieser Ansicht, gemessen am ganzen Portfolio.“ (`.soll-view-cash__note`,
0.8rem, muted; English "Applies to every tree and every plan version of
this view, measured against the whole portfolio."). The row is a quiet
elevated panel (`--color-bg-elevated`, the border colour, `--radius-md`),
because it is a second form beside the plan's; both themes take it from
the tokens.

**The line is a bar of labelled controls** *(closing act, 2026-12-05)*:
the label and its control are one group of
`PortfolixirWeb.ControlBar.bar/1` (`.soll-view-cash__bar`, floor 560;
"Labelled controls start on one edge", amendment of 2026-11-08), and the
field with its unit and its save are the group's one control
(`.soll-view-cash__control`). The first build drew the row as a grid of
its own, which the layout walk reads as a labelled control outside every
bar. The bar keeps the panel's type (the label at 0.9em in the body
colour), not the 12.5 px muted line of a bar over a chart.

**The note is one sentence** *(closing act, 2026-12-05)*: the board's
string was two („… dieser Ansicht. Gemessen am ganzen Portfolio.“), and
a free paragraph runs to one sentence of at most 25 words (open prose,
amendment 2026-11-02, I1); both facts stay, joined by a comma.

**Once the bar is at most 560 px wide** (its floor; a window of about
618 px and below, the phone's 390 px among them) the label takes a line
of its own, and the field and its save share the next; the note stays
under them. The line needs 416 px in Inter and 437 px in DejaVu Sans in
German, its widest. The first build switched at a window of 720 px; the
bar's own width decides now, as for every bar, so between 619 and 720 px
the label stays beside its field, where it fits. Under about 350 px of
window the save takes a line under the field, at the field's edge.

**Behaviour.** The save writes the cash target and nothing else
(`Targets.set_cash_target/4`); a blank field clears it. Enter in the
field saves. The answer names what happened: „Cash-Ziel der Ansicht
gespeichert: 5 %.“ or „Cash-Ziel der Ansicht gelöscht.“; an unchanged
figure answers „Keine Änderungen zu speichern.“. The focus stays where
it was. A figure outside 0 to 100, or with more decimals than the store
keeps, is refused in the page's result line; the field is marked
(`aria-invalid`) and described by its note and the refusal. A figure
typed and not yet saved stays in the field while the plan's table is
edited, and counts nowhere until it is saved.

**Accessibility.** The label is programmatic; the note is the field's
description (`aria-describedby="soll-view-cash-note"`); the two saves of
the section carry different names.

### The plan's table

**The cash row has no field.** Where the input stood, the table shows
the stored figure: „Cash-Ziel der Ansicht“ with the small line „oben
geändert, zählt hier mit“ under it, and the figure in the weight
column (`.soll-row--cash-read`, `data-role="soll-cash-read"`, muted,
tabular). The figure is a cell's, so its sign is attached („5%“), as on
the Σ beside it („100%“) and every figure in a cell; the sentences around
the table (the Σ row's parts, the confirm, the empty state, the answers)
write „5 %“. A view without a cash target has no such row.

**The Σ row names its parts**: „Σ Kategorien 95 % + Cash-Ziel 5 %“
(`data-role="soll-sum-parts"`), and „Σ Kategorien 95 %“ without a cash
target. The parts are `PlanSum`'s category sum and the stored cash
target; the Σ figure beside them and the row „Nicht verteilt“ are
unchanged, and they equal the allocation read's `top_level_target_sum`.
The parts follow every input of the table, as the Σ does.

**„Plan speichern“ writes no cash target.** On a draft the table shows
the stored figure as on the active plan; the former hint „folgt dem
aktiven Plan, bis diese Version aktiviert ist“ is gone, and with it the
cell it widened between 641 and 1080 px (polish list, #1329). On an
archived version the plan's fields are disabled and the row above is
not.

### Deleting a plan, and the state without one

**The confirmation says what stays.** With a cash target: „Plan dieser
Ansicht löschen? Das Cash-Ziel der Ansicht (5 %) bleibt und steuert
weiter.“. Without one the former sentence stands, and is true: the
Wealth page falls back to actual-only for the view.

**The empty state says what steers.** With a cash target, a second
sentence under the first (`.soll-empty__steers`,
`data-role="soll-empty-steers"`, body colour, because it states a figure
in force): „Die Kategorien haben kein Ziel. Cash wird am Cash-Ziel der
Ansicht gemessen: 5 %.“. Without a cash target it is absent.

**„Aus anderer Ansicht übernehmen…“ brings no cash target**: it prefills
the categories' weights, and the view keeps its own.

Measured by `test/browser/plan_cash_row.js` at 1200, 901 and 390 px, in
Inter and in DejaVu Sans, on the German page under a 69-character view
name, with a plan, on an archived version and without a plan.

## Amendment 2026-12-09 — The chart language, and the large tiles filled *(Sprint 38 K1 to K5, C1 to C3, FR-60; ADR-0062's amendment of 2026-12-08, points 1 and 2; boards 02 and 03 of `mockups/ux-design-2026-12-08-sprint38/`, as adopted; plan D-1)*

Sprint 38 drew every plot a widget draws in one idiom, and filled the
large tiles of the dashboards the app opens first. This amendment says
what the build draws, read from the code on the sprint branch:
`PortfolixirWeb.Components.ChartPlot.course/1` and `ChartPlot.frame/1`
(`lib/portfolixir_web/components/chart_plot.ex`), `ChartAxis`
(`chart_axis.ex`), the region of `priv/static/app.css` between
`/* --- chart language: begin (Sprint 38 K1) --- */` and
`/* --- chart language: end --- */`, the blocks `S38 K1` to `S38 C3` at
the end of `app.css`, and the widgets. **Where the build and board 02 or
03 differ, the build is named below and the code is the truth.**

**It replaces**, each marked „*Replaced by the amendment of 2026-12-09*“
at its place:

- of 2026-11-07 (the stacked value chart), the bands' strengths
  (`fill-opacity` 0.8, the part below zero 0.75 and then 0.6, the hover's
  0.85), the legend's swatches at `opacity: 0.8`, and the axis values in
  9 px monospace inside the plot's view box (the `ChartScale` hook,
  `--chart-upx`) for the Value series. The TTWROR series' lines chart
  (`StackedChart.lines/1`) is not on the language yet and keeps its axis;
- of 2026-11-19 (the Wealth polish pass), ② the stack's 88-unit gutter
  and `data-axis-inside-below`;
- of 2026-11-21, the cycle card „‹Name›-Zyklus“ as the body of
  „Bitcoin-Zyklus“;
- of 2026-11-26, „Kind by kind“'s „Bitcoin-Zyklus“ XL drawing the
  security's chart on the range „Zyklus“;
- of 2026-12-03, the content table's cells for „Gesamtwert“ L,
  „Wertentwicklung“ L and XL, „Tops und Flops“ L, „Allokation und Drift“
  L, „Crashes im Vergleich“ L, „Bitcoin-Zyklus“ L and XL, „Crash-Chart“ L
  and XL and „Beitrag je Position“ L; „Left out, never cut“'s „„Gesamtwert“
  at L … draw the whole note“; and the list „Not built yet“.

The 180 px course the L tiles drew (`Line.chart/1` and its `.widget-line`
rules) was never written here; it is gone, with no caller left.

### The eight rules, as built *(board 02 A; ADR-0062's amendment of 2026-12-08, point 1)*

1. **A course** is one line in the accent colour (`--chart-series`),
   `--chart-line` (2 px) wide, round caps and joins, over an area that
   fades from `--chart-area-top` (24 %) at the line to `--chart-area-foot`
   (nothing) at the plot's foot, with a dot on its last value. **An S's
   miniature** (`Line.sparkline/1`: „Gesamtwert“ S, „Wertentwicklung“ S
   and its compact form, „Snapshots“ S) is the same drawing at
   `--chart-line-mini` (1.5 px), with its fading area, no axis and no dot.
   A course is never coloured by the period's sign.
2. **Parts of a whole** — the stacked chart's bands (Wealth's Value
   series and „Wertentwicklung nach Kategorien“ XL) and the allocation's
   ring — are a wash of the part's own colour at `--chart-part-wash`
   (45 %) with an edge in the full colour, `--chart-part-edge` (1.5 px):
   a band's upper edge (a band below zero, its foot), a piece's outer
   arc. **A small mark carries the full colour**: a legend's swatch, the
   share bars of „Allokation und Drift“ L. Every part has its legend row;
   a colour never names a part alone.
3. **A marked span of time** is a wash with an edge at its start and its
   end, never a block: a crash window in `--chart-span` at
   `--chart-span-wash` (12 %), a running one at
   `--chart-span-running-wash` (20 %); an analog band of „Bitcoin-Zyklus“
   a box, a window in time by a range in price, in the quiet
   `--chart-band` with the same strengths, so it never reads as a crash.
   **What is estimated is dashed, and nothing else is**: an estimated
   span's edges and the estimated next halving's mark. A span's name
   stands on the plot only where it fits whole and crosses no rule (the
   hooks below); a line under the plot names every span.
4. **Horizontal hairlines at round values**, solid, in `--chart-rule`,
   `--chart-edge` (1 px), non-scaling. Their values stand in a gutter
   outside the plot, never on a line or an area. The zero line of the
   stacked chart is drawn over its bands in `--chart-zero`.
5. **Type in a plot** is the interface's type (`--font-sans`) at
   `--chart-type` (12 px), tabular figures, weight 400, in `--chart-text`
   (a span's or a box's name 600). Every value, date and name is HTML
   beside, under or over the plot, never SVG text, so it never scales.
   No monospace, no text in a line's colour.
6. **A signed bar** (`Widget.bar/1`, under every list of comparable
   figures: „Tops und Flops“ M and L, „Beitrag je Position“, „Erholer
   nach Crashes“) is 6 px high on a track in `--chart-track`, with one
   zero mark across it (1 × 10 px, `--chart-zero`); its fill runs from
   zero in `--chart-gain` or `--chart-loss`, its free end round; the
   largest figure listed fills 45 % of the track. The gain and loss
   colours belong to figures and to these bars, never to a course.
7. **One role, one token.** Every colour and opacity a plot rule paints
   with is a `--chart-*` token in the region; the tokens are defined on
   `:root`, `[data-theme]` and `[data-accent]`, so they follow the theme
   and the accent, and the colour system (idea I48) changes their values
   and no drawing. A part's own colour is data and stays inline (the
   category's colour, cash, the unassigned rest); its strength is the
   token's.
8. **A plot fills its slot, and its type never scales.** The geometry is
   drawn in a box stretched to the plot's area
   (`preserveAspectRatio="none"`, every stroke `vector-effect:
   non-scaling-stroke`), the figure is `height: 100%` of the slot it
   stands in, and the text around it keeps its size at every width. Where
   rule 8's technique is concerned, the plan's D-4 let the build change
   it; it did not.

### The tokens *(`app.css`, the chart language's region)*

| Token | Value | Role |
|---|---|---|
| `--chart-series` | `var(--color-accent)` | the course, its area's colour, the last value's dot; the cycle legend's course swatch |
| `--chart-area-top` | `0.24` | the area's strength at the line |
| `--chart-area-foot` | `0` | the area's strength at the plot's foot |
| `--chart-part-wash` | `0.45` | a part's wash: a band, a piece of the ring |
| `--chart-part-edge` | `1.5px` | a part's full-colour edge |
| `--chart-part-hover` | `0.62` | the wash under the pointer: a band that sets a filter, a piece of the ring |
| `--chart-part-other` | `var(--color-chart-other)` | „Sonstige“, the stack's rest band and its edge |
| `--chart-span` | `var(--color-danger)` | a crash window's wash and edges; its legend swatch |
| `--chart-span-wash` | `0.12` | a span's and a box's wash |
| `--chart-span-running-wash` | `0.2` | a running span's and a running box's wash |
| `--chart-band` | `var(--color-text-muted)` | an analog band's wash and edges (Sprint 38 K5) |
| `--chart-mark` | `var(--color-warning)` | a halving's rule across the plot (K5) |
| `--chart-track` | `var(--color-border)` | the track of a signed bar and of a share bar |
| `--chart-rule` | `var(--color-border)` | the hairlines; the day's mark on the cycle's picture |
| `--chart-zero` | `var(--color-border-strong)` | the stack's zero line and the signed bar's zero mark: one role, where zero is (see below) |
| `--chart-gain` | `var(--color-positive)` | a signed bar's fill for a plus (C3) |
| `--chart-loss` | `var(--color-danger)` | a signed bar's fill for a minus (C3) |
| `--chart-text` | `var(--color-text-muted)` | the plot's type: values, dates, names, the legends |
| `--chart-surface` | `var(--color-chart-surface)` (`#ffffff` light, `#131a23` dark) | the dot's 2 px ring, the gap between two pieces of the ring and between two parts of a share bar |
| `--chart-line` | `2px` | a course |
| `--chart-line-mini` | `1.5px` | an S's miniature |
| `--chart-edge` | `1px` | a hairline, a span's or a box's edge, a mark |
| `--chart-type` | `12px` | the plot's type |

**`--chart-zero` is defined once.** K3 set it to
`var(--color-border-strong)` for the stack's zero line, and C3 defined it
again, as a muted mix, for the bar's zero mark; the later definition
repainted the stack's line. The closing act kept one definition, K3's,
for both marks of zero (rule 7), and
`test/invariants/chart_language_css_test.exs` names a token defined
twice in the region.

### The plot's anatomy *(`ChartPlot.course/1`; K1, K4, K5)*

A `figure.chart-plot` (`role="img"`, named by the caller's `label`, its
parts `aria-hidden`), a grid of two columns and two rows:

- **The gutter** (`.chart-plot__y`, column 1): the values of the
  hairlines, right-aligned, as wide as the widest of them (a hidden sizer
  holds them all), each centred on its hairline. The values come from
  `ChartAxis.plot_ticks/3`: about four, in round steps (1, 2, 2.5 or 5
  times a power of ten), the range widened to the step's multiples at or
  around the lowest and highest value, and to 0 with `from_zero`. A log
  axis (`scale: :log`) takes `ChartAxis.plot_log_ticks/3`: the powers of
  ten, or with them 3×, or 2× and 5×, whichever is closest to the count,
  and round linear steps for a narrow range. A money axis prints whole
  amounts at the step's places; a percent axis signs its values („+5,0 %“,
  „−2,5 %“, „0,0 %“).
- **The area** (`.chart-plot__area`, column 2): one SVG, a 1000 × 1000
  box stretched to it, holding from the back: the spans, the boxes, the
  hairlines, the marks, the course's area (a gradient per plot) and the
  course. Over it, HTML: **the dot** on the last value (8 px, a 2 px ring
  in `--chart-surface`), and at XL of „Bitcoin-Zyklus“ the boxes' names.
  The figure keeps 6 px at its right and half a line at its top, so the
  dot and the top value stand whole (K1's fix of the first slice).
- **The dates** (`.chart-plot__x`, under the area): month starts over a
  period longer than two months (a year's first month by its year over
  more than eighteen months), else every n-th day; at most five, none
  within 6 % of an end. A caller may name its own (`dates`: the
  halvings' months, „≈“ before an estimated one); one at an edge is
  anchored there.
- **The label row** (`has-labels`, a row above the area; K4): a span the
  caller names (`label`) has its name in a room from its start to the
  next named span's start or its own end. The server draws every name
  hidden; the hook **`PlotSpanLabels`** (`layout_view.ex`) marks
  `data-fits` on each name whose words fit its room whole, again on a
  resize, once the fonts are in and after each patch. A name that does
  not fit is absent, never cut; without script none stands, and the
  legend still names every span. The crash chart names a window whose
  start it draws (the running one „läuft ‹Fall›“, an unnamed one its
  fall); one that began before the period has none.
- **Marks and boxes** (K5): `marks` are rules across the plot at a date
  (`--chart-mark`, the estimated one dashed, the day's in
  `--chart-rule`); `boxes` are windows in time by ranges in price, whose
  prices widen the value axis. A box's name waits hidden with its places
  (right of the box, left, above, under); the hook **`PlotBoxLabels`**
  sets it at the first where it stands whole inside the area, across no
  rule (a hairline, a mark, a box's edge) and over no wash, other name,
  the dot or the course, with a fifth of its width to spare so DejaVu
  Sans fits where Inter did; else it is absent and the tile's companions
  carry it.
- **`ChartPlot.frame/1`** (K3) is the same frame around geometry its
  caller draws in its own units (`box`): the stacked chart keeps its
  960 × 320 units, so the Total line „ab 0“ (I43) lands where it did; the
  zero line lies over the caller's geometry, the other hairlines under
  it; dates are placed by date.
- **Fewer than two points draw nothing**; the caller says so in one
  quiet line in the body: „Ein Tag: keine Linie“, „Kein Tag in diesem
  Zeitraum: keine Linie“ (`Line.too_few_days/1`), „Weniger als zwei
  Schlusskurse seit dem Halving: kein Bild.“
- **The privacy mode**: an axis of amounts keeps its hairlines and draws
  no value, and the dot carries no `data-value`; a percent axis keeps its
  values, as every ratio does.
- **Floats exist only as coordinates**; every value reaches the plot as a
  `Decimal`, and the course's points are thinned to about 300 with the
  first, last, lowest and highest kept (`Line.thin/1`, the crash chart's
  and the cycle's own).

### The large tiles, as built *(board 03; ADR-0062's amendment of 2026-12-08, point 2)*

Every figure is the kind's own read; no tile computes one anew (plan
D-6), and the API and the MCP companion did not change. The cells below
replace those of the amendment of 2026-12-03 for these kinds and sizes;
its other cells stand.

| Kind (`key`) | Size | Figure · line | Companions | Body | Footer |
|---|---|---|---|---|---|
| Gesamtwert (`total_value`) | L | the total and its currency (the 34 px hero) · the period's TTWROR | the M's three: the period's result, its IRR (under a year its MWR), the cash quote | the value's course with its money axis, filling the body; its last point the performance read's end value | the note in brief („Nicht alles enthalten“), the whole note in its tooltip and for a screen reader; the view; „In Vermögen →“ |
| Wertentwicklung (`performance`) | L | the TTWROR, by its sign · „TTWROR · ‹from› – ‹to›“ | the IRR (under a year the MWR), „Zuflüsse netto“, „Endwert“ | the cumulative TTWROR's course in percent, from zero; its last point the figure | the view, „Ganze Ansicht →“ |
| Wertentwicklung (`performance`) | XL | none · „Wert · Ebene Kategorien · ‹TTWROR› TTWROR in ‹Zeitraum›“ | — | the stacked chart (rule 2) at the body's full height, beside the legend table from a 600 px body, under it below; the basis line under the table | as before |
| Allokation und Drift (`allocation_drift`) | L | — | — | „Ist“ and „Soll“ as two share bars (rule 2's small marks), a part per table row above zero, the rest the track; the top level's table, a swatch in each row; „Größte Abweichungen darunter“, at most three categories one level down off by ±5 pp or more, each with its drift and its „≈ zum Soll“; the note on one line, „≈ zum Soll: nur Anzeige, kein Auftrag“ | the plan, „Ziele bearbeiten →“ |
| Tops und Flops (`movers`) | L | — | — | the switch „Kursrendite · Beitrag“ in the head; the highest and the lowest side by side, as many rows a half as stand whole: seven (`limit: 7` on the movers read), a row with a second line counted as one and a half (on „Tag“ four); each row a name, its figure and its signed bar; one line for the rest and for what has no figure | as before |
| Beitrag je Position (`contribution`) | L | the period's result with its currency, by its sign · „Ergebnis der Periode · Summe aller Beiträge“ | — | the six largest contributions with their signed bars; „n weitere in der Liste“ | as before |
| Crashes im Vergleich (`crashes`) | L | the benchmark's return in the newest window (the running one first) · the benchmark, the window and its dates | „Fenster“ (all the read answers), „Tiefstes im Depot“ or „im Katalog“, „Erholt“ („0 von 2“) | the four newest windows, two lines a row: the window's and the lowest security's name on one line each (name slots), the dates („start → low“) and the lowest's figure whole on the second | as before |
| Crash-Chart (`crash_chart`) | L · XL | the period's last close and its currency · the benchmark, „Schlusskurs ‹date›“ | „Erster · ‹date›“, „Tief“, „Hoch“; at XL also „Fenster im Zeitraum“ | the closes as a course (rule 1), each window a span (rule 3), its name above it where it fits; under the plot the legend, the newest four windows whole with their dates and their fall beside their swatches, side by side from a 640 px body, and one line counting the older ones („2 ältere Fenster, alle unter Risiko“) | „Preise, ohne Urteil“, „Alle Fenster →“ |
| Bitcoin-Zyklus (`bitcoin_cycle`) | L | „Tag ‹n›“, the days since the last confirmed halving · the security, „seit dem Halving vom ‹date›“ | the next low's and the next top's analog bands, each with its state, both ends of its price range, its window and each part's n (ADR-0060) | the closes since the halving on a log axis, the halvings as marks (the next, estimated, dashed), the day a hairline, the bands as boxes; a legend line under it | „Analog-Band, kein Kursziel“, „Ganze Ansicht →“ |
| Bitcoin-Zyklus (`bitcoin_cycle`) | XL | as L, and the last close and its date on the line | — | the bands at the picture's left from a 560 px body (above it below that); the picture at the tile's size, each band's name in free room beside its box | „Analog-Band aus den gespeicherten Zyklen, kein Kursziel · Achse logarithmisch“, „Ganze Ansicht →“ |

*Replaced by the amendment of 2026-12-16 in every footer cell above that names „In Vermögen
→“, „Ganze Ansicht →“ or „Alle Fenster →“; „Ziele bearbeiten →“
stays.*

**Where the build differs from board 03** (each decided by its story,
its reason in its commit; plan D-4):

- „Wertentwicklung“ L's line names the period by its dates, as the board
  wrote it; the companions' words are the board's.
- The stacked chart's part below zero takes the same wash as the part
  above (I33's lighter lower part is gone); its dates fall by date, not by
  index.
- „Tops und Flops“ L: a row's second line (a „Tag“ row's dates, „verkauft“)
  stays and the half draws fewer rows; a contribution reads without
  „ EUR“ (the basis names it); the rest line keeps the reason wordings it
  had („2 ohne Kursrendite: …“) rather than the board's „3 ohne: …“.
- „Crashes im Vergleich“ L: the second date is the window's low, „start
  → low“, as the Risk tab reads it (the start without its year where both
  are in one year and the locale writes the day first); the running window
  reads „seit ‹Start›, läuft“. Under a 400 px body „Erholt“ is left out
  whole, under 300 px also the lowest.
- „Crash-Chart“: the legend writes both dates whole; a manual window's
  row has no fall; a window's name stands in a row above the plot, not on
  its wash, where a hairline would cross it.
- „Bitcoin-Zyklus“: the day counts to today; one security a tile (the
  first with the view); a band's edges are solid and only the estimated
  halving is dashed (rule 3 over the board's dashed outline); the bands'
  colour is the new `--chart-band`, the halvings' `--chart-mark`; the day
  is a hairline named „heute“ in the legend; the dates under the plot are
  the halvings („≈“ for the estimated) and the period's end. An event
  without a band says that no part has enough data, with each part's n.
- „Allokation und Drift“ L: without an active plan, no bars, no deeper
  rows and no swatches; under a 340 px body „≈ zum Soll“ and the note
  are left out whole, under 300 px the drift bar gives way.

**Unchanged:** every S and M (but the miniature's area), „Verkaufsrückblick“
L, „Datenqualität“ L, „Abseits des Ziels“ L, „Beitrag je Position“ XL,
„Abstand zum Hoch“ L and XL, „Erholer nach Crashes“ L and XL (but their
bars, rule 6), „Kennzahlen des Portfolios“ M. **Sprint 39** builds
„Abstand zum Hoch“ L, „Erholer nach Crashes“ L and XL, „Kennzahlen des
Portfolios“ M and the page sections' axis type, with the width classes
(ADR-0062's amendment of 2026-12-08, point 3). *Built: the amendment of
2026-12-11.*

**The pages that share a drawing changed with it**: Wealth's stacked
chart (the Value series at *Kategorien* and *Wertpapiere*) and the
allocation's ring on Wealth's tab „Allokation & Ziele“. The security
page's charts, the cycle page and the TTWROR lines are not on the
language (ideas I48 and I51; the plan, „Left out“).

### Laid out by the body's own width *(`S38 K1`)*

Every tile's body slot is a container of its own width,
`.dashboard-widget [data-slot="body"] { container: tile / inline-size }`
— the body, never the tile, which is a subgrid of the dashboard's lines
and cannot be one. Each L and XL above asks `@container tile` how wide
its body is, from 288 px, so Sprint 39 changes the width classes and not
these tiles: the stack beside its legend from 600 px, the crash chart's
legend rows side by side from 640 px, the cycle's bands beside the
picture from 560 px, „Allokation und Drift“ at 340 and 300 px, „Crashes
im Vergleich“ at 400 and 300 px, „Tops und Flops“' halves closer under
360 px. Each story checked its tile at 462 px, at the narrower grid's
width and at 288 px.

### The gates

- **`test/invariants/chart_language_css_test.exs`** (rule 7) reads
  `app.css`: every token of the rules is defined in the region; every
  painting declaration (fill, stroke, colour, background, the opacities,
  box-shadow …) of a rule in the region names a `var(--chart-*)`, never a
  literal colour or opacity; and a family the language draws
  (`chart-plot`, `crash-chart`, `widget-spark`, `stack-band`,
  `sunburst-seg`, `cycle-plot`, `drift-share`, `widget-bar`) is painted
  in the region only, a rule elsewhere laying it out at most. Its attack
  case refuses a literal opacity, a hex and an `rgb()`.
- **`test/browser/chart_language.js`** (`chart_language_test.exs`) walks
  every starter dashboard and the gallery's dashboards (every kind in
  every grid size; „Zeile“ left out) on the review seed, light and dark,
  at 1200 × 900, 834 × 1112 and 760 × 580, in Inter and in DejaVu Sans,
  and measures every plot (a `[data-chart]`, or an SVG at least 48 ×
  120 px in a tile): its type at 12 px or more, in the interface's type,
  inside its plot and across no rule; the last value's dot whole on its
  plot; the plot at least 95 % of its slot's height (the closest
  `[data-plot-slot]`, else the tile's body slot); no filled shape larger
  than a twentieth of the plot at an opacity of 0.5 or more; one stroke
  width for every course on a page. Its `@pending` list, the tiles a
  later story would rebuild, is empty at the sprint's end. Its attack
  mode shrinks a value to 10 px, sets one in monospace, moves a date
  across a hairline, halves the plot, lays an opaque block on it, draws
  a second course at 3 px and pushes the dot past the edge, and sees each
  named.
- The stories' own walks hold their tiles: `dashboard_crash_chart.js`
  (the legend and the names on the plot), `dashboard_crashes.js` (two
  lines a row, four rows whole), `dashboard_lists.js` (the rows that fit
  at 462 × 448 and in a 288 px body, in both fonts), `stacked_parts.js`
  and `wealth_polish.js` (no value on a band, at 1200 and 390 px); and
  `dashboard_lines.js` and `widget_anatomy.js` still pass on every tile
  (plan D-1, criterion 6).

## Amendment 2026-12-11 — A size in every width class, and the last large tiles filled *(Sprint 39 W1 to W5, R1 to R3 and A1, FR-60, idea I65, #1594; ADR-0062's amendments of 2026-12-08, points 2 and 3, and of 2026-12-10, points 1 to 7; board 02 of `mockups/ux-design-2026-12-10-sprint39/`, variant A, as adopted; plan D-1)*

Sprint 39 built what ADR-0062's amendment of 2026-12-08 decided for the
narrow widths — a size is one content in every width class, the width
decides only the arrangement — with the six rules of board 02 that the
amendment of 2026-12-10 made precise. It also filled the three large
tiles Sprint 38 left, and set two page sections' axes in the chart
language's type. This amendment says what the build draws, read from the
code on the sprint branch: `PortfolixirWeb.Dashboard.Widget`
(`units/1`, `items/3`, `frame/1`, `size_switch/1`), the blocks `S39 W2`,
`S39 W3`, `S39 W4`, `S39 R1`, `S39 R2` and `S39 A1` of
`priv/static/app.css` and its rules for the two narrow classes, the
widgets `distance_to_high.ex`, `rebounders.ex` and `risk_lens.ex`, and
`SecurityChart`. **Where the build and board 02 differ, the build is
named below and the code is the truth.** No figure moved: every figure
is the kind's own read, nothing stored changed, and the API and the MCP
companion did not change (plan D-6; the amendment of 2026-12-10,
point 8).

**It replaces**, each marked „*Replaced by the amendment of
2026-12-11*“ at its place, every line that gives a sized tile a compact
form or the middle class two columns of them:

- of 2026-11-21, the body „in two forms“, the compact type floor's „the
  compact form“ of a sized tile, and the widgets' column of „The three
  width classes“ (compact: one column of compact forms; medium, 600 to
  999 px: two columns of compact forms, filled column by column);
- of 2026-11-25, „The compact class sets the families as a phone's home
  screen“;
- of 2026-11-26, „The compact class is the same surface … a hairline
  between the compact forms“, the anatomy's „In the compact forms“
  (items 1, 3, 4 and 5), the period mark's „The compact forms draw them“,
  and in „Kind by kind“ „Erholer nach Crashes“ XL's three lists side by
  side;
- of 2026-12-03, the classes' „two columns from a 600 px window“, „an L
  and an XL in the kind's compact form where it has one“, and the content
  table's cells for „Abstand zum Hoch“ L, „Erholer nach Crashes“ L and XL
  and „Kennzahlen des Portfolios“ M.

**What stays: a section („Zeile“, „Ganz“) keeps its narrow form** — its
table as a list, the section's own phone layout (`.widget__compact`,
drawn by `Widget.frame/1` for a section only). A section has no size
that decides its content, and the trial drew four of the six sections
of „Bestände“ past their tile's edge in the grid's form; the pass that
adds widgets (idea I60) reworks them (the amendment of 2026-12-10,
point 7). The 2026-11-26 lines on „Zeile“'s compact form therefore stand.
The kinds' compact slots, their CSS and their strings, which no sized
tile draws any more, go with Sprint 39 W6.
*Replaced by the amendment of 2026-12-16: a section draws its one form in every class,
its tables as rows under a 440 px tile; the compact forms and their
slot are gone (Sprint 41 N2 to N5).*

### The three width classes, as built *(ADR-0062 §6; the amendment of 2026-12-08, point 3)*

| Class | Where | The tiles |
|---|---|---|
| **one column** | under a 600 px window (`@container dashboard (width < 720px)`, no `@media (width >= 600px)`) | each tile the full width and as high as its content, one under the other in the stored reading order |
| **a grid of two units** | from a 600 px window to a 720 px dashboard (`@media (width >= 600px)` inside `@container dashboard (width < 720px)`) | `grid-template-columns: repeat(2, minmax(0, 1fr))`; every tile spans 2, a tile with `data-units="1"` spans 1; each row as high as its content, in the reading order |
| **the 12-column grid** | from a 720 px dashboard (`@container dashboard (width >= 720px)`) | unchanged: each tile at its `col` and `row` with its size's span, fixed 7rem rows |

- **The class is the dashboard's width and the window's**, never the
  device's. A 960 px window with the sidebar open gives a dashboard under
  720 px, so the grid of two units; a folding phone opened shows the same
  sizes as closed.
- **Every sized tile (S, M, L, XL) draws its one form in every class**:
  the grid's form, `.widget__wide`, with its parts in their `data-slot`s.
  The frame draws no compact form for it. Under a 720 px dashboard there
  is no subgrid and no fixed row: **each tile is as high as its content**,
  and its slots stand one under the other in the anatomy's order.
- **The pairing** (`Widget.units/1`, a pure function over the stored
  sizes in reading order, no device read): two S that follow one another
  get 1 and 1; any other S gets 2; an M, an L, an XL and a section get 2
  and end a run of S. `Widget.items/3` puts the result on each item and
  the frame writes it as `data-units`. Five S in a row are 1, 1, 1, 1, 2.
- **The phone's type step in both narrow classes** (rule 6 below): a
  sized tile's one form carries the step the compact forms had.
- **One stored layout** (#1481): the narrow classes read it in its
  reading order; no phone-only order is stored.

### Board 02's six rules, as built *(the amendment of 2026-12-10, points 1 to 6)*

Every rule sits under `@container dashboard (width < 720px)`, so the
12-column grid is untouched. A rule that asks a tile's width asks
`@container tile (width < 404px)`: the body slot is the `tile` container
(Sprint 38 K1), and a 440 px tile has a 404 px body (18 px of padding a
side).

1. **A list's count is its size's**, in every class. „Tops und Flops“ L
   shows seven and seven at 393 px as at 1200 px, M three and three;
   „Beitrag je Position“ L six, XL eight; „Abstand zum Hoch“ L nine, XL
   eight; „Erholer nach Crashes“ up to seven a window (three where an L
   holds three windows). A switch a kind keeps chooses **one body in
   every class**: „Kursrendite · Beitrag“ of „Tops und Flops“ L takes the
   line under the title off the grid, two options of 44 px, the chosen
   one filled with the accent as `.widget-switch` is; „Im Depot ·
   Katalog“ of „Erholer nach Crashes“ and „Crashes im Vergleich“ the
   same. Board 04's margin note of three and three is withdrawn.
2. **A plot off the grid is 56 % of its tile's width high**, at least
   160 px and at most 280 px. A registered length `--plot-off-grid`
   (`@property`, inherited as pixels) is computed on an L or XL tile as
   `clamp(160px, calc(0.56 * (100cqi - 2 * var(--surface-hairline))),
   280px)` — the tile's width, since an L and an XL take the whole
   grid in both narrow classes — and `.chart-plot` in such a tile takes
   it as its height; the plot's own slot (`[data-plot-slot]`) is as high
   as the plot, never stretched by a legend beside it. A 359 px tile
   (393 px window) gives 201 px, a 664 px tile (700 px) 280 px. It
   reaches „Gesamtwert“ L, „Wertentwicklung“ L and XL (the stacked
   chart's cell carries `data-plot-slot`), „Crash-Chart“ L and XL and
   „Bitcoin-Zyklus“ L and XL. An S's and an M's miniature keep their
   height. On the grid the chart language's rule 8 stands: a plot fills
   its fixed tile.
3. **A table under 440 px of tile is rows**: the name on one line, the
   leading figure beside it, the other figures on a second line; no
   column a size shows on the grid is dropped in another class.
   „Allokation und Drift“ L keeps Ist, Soll and Drift on a category's
   first line and its „≈ zum Soll“ on a second, at the right, the head
   mirrored; the deeper rows keep their amounts on their second line, and
   the note stays. „Crashes im Vergleich“ L draws a window's row as two
   lines of two cells (the window and the benchmark, then the lowest and
   „Erholt“), the head mirrored. „Abstand zum Hoch“ L and XL draw the
   name and the distance, the bar across, then „52W-Hoch“ and „max.
   Rückgang“ with their labels, and no table head. „Abseits des Ziels“ L
   sets the category with its drift on one line, the amount on the
   second, the drift bar under the row.
4. **What stands side by side stands one under the other under 440 px of
   tile**, in the order it is read: the halves of „Tops und Flops“ L and
   M („Höchste“ over „Niedrigste“); „Beitrag je Position“ XL in one
   column, each row's value course („100.000,00 → 129.000,00 EUR“) on its
   second line; „Erholer nach Crashes“' columns, each the body's width;
   a plot and its legend (the stacked chart, the crash chart's legend);
   „Bitcoin-Zyklus“ XL's bands over its cycle. A name in such a row
   stays on one line, cut with „…“ and whole in its tooltip.
5. **A lone S takes both units** in the grid of two units: two S that
   follow one another share a row, an S with no S beside it would leave a
   hole, so it spans both (`data-units` 2). The reading order stays in
   every case.
6. **The phone's type** stays in both narrow classes, now on a tile's
   one form: text 16 px (a figure's sub-line and a note 15 px), the
   figures 28, 30 and 22 px through `--widget-figure-s`, `-m` and
   `-secondary`, nothing under 12 px (the two 11 px labels of the grid,
   the halves' heads of „Tops und Flops“ L and the currency of „≈ zum
   Soll“, reach 12 px), targets of 44 px each way.

### The size switch, in every class *(ADR-0062 §7 as amended on 2026-12-08, point 3; Sprint 39 W5)*

- **The edit mode offers the size switch on every sized tile whose kind
  takes more than one size, at every width** (`Widget.size_switch/1`,
  drawn by `Widget.frame/1`; its event `edit_resize`, the width-blind
  `Dashboard.Edit.resize/3`). Since a size is one content in every class,
  a size changes the tile in place there too, its note („‹Titel› ist jetzt L“)
  and „Rückgängig“ the frame's as on the grid.
- **In the two narrow classes it stands under the tile's footer**, at its
  right end, in the tile's flow (`align-self: flex-end`), each size a
  44 px target; after a resize the focus goes to the new size. On the
  12-column grid nothing changed: the switch at the foot's right end.
- **The handle drags on the 12-column grid only**; under a 720 px
  dashboard it is hidden and ↑ and ↓ („nach oben“, „nach unten“) move a
  tile by one in the reading order, said with its position. „Fertig“
  stores the order, which the grid then draws.

### The three tiles' cells *(ADR-0062's amendment of 2026-12-08, point 2; Sprint 39 R1 to R3)*

The cells below replace those of the amendment of 2026-12-03 for these
kinds and sizes. Every figure is the kind's own read: „Erholer nach
Crashes“ asks its existing ranking for `limit: 7` where it asked for
five, and nothing is computed anew.

| Kind (`key`) | Size | Figure · line | Companions | Body | Footer |
|---|---|---|---|---|---|
| Abstand zum Hoch (`distance_to_high`) | L | — | — | **nine** held securities, the farthest below their high first: each name on one line (a `bdi` cut with „…“, whole in its tooltip), the distance with a signed **bar from zero** (`Widget.bar` with `zero: :start`, the largest listed filling 90 %), „52W-Hoch“ and „Größter Rückgang“; a security with no 52-week high last, „—“ for its figures and no fill; under a 404 px body two lines a row (rule 3) | „26 weitere in der Liste · Kurse in EUR“ — the currency named only where every listed high is in it, else each high keeps its own —; „Wertpapiere →“ |
| Abstand zum Hoch (`distance_to_high`) | XL | — | — | eight rows, the table as before with the head „52W-Hoch“, no bar; under a 404 px body two lines a row | as L |
| Erholer nach Crashes (`rebounders`) | L · XL | — | — | the switch „Im Depot · Katalog“ in the head; **a column per window that has an answer**, of the last three windows whose fall has ended, newest first, sharing the body's whole width whatever their count (`minmax(0, 1fr)` tracks, each column a subgrid of heading, span line and rows); a heading „Nach „‹Fenster›““ on one line, the span „bis 3 Monate nach dem Tief des Fensters“ (a list still inside its three months „bis heute gemessen, vollständig am ‹Datum›“); up to **seven** rebounders a column, **three** where an L holds three windows, each with its bar; „mehrfach“ marks a name in more than one drawn column. A window no security answered draws no column; where none answered, the tile says „Kein Wertpapier lieferte einen Wert.“ | the scope („… · keine Prognose“), „Alle Fenster →“ |
| Kennzahlen des Portfolios (`key_figures`) | M | **the volatility** over a year, by the Risk tab's read · „Volatilität p. a. · tägliche Renditen · 1J“ | „Max. Rückgang“ and „Risikoadjustierte Rendite“ (`Widget.companions/1`) | — | „Ganze Ansicht →“ |

*Replaced by the amendment of 2026-12-16 in the footer cells above that name „Wertpapiere
→“, „Alle Fenster →“ or „Ganze Ansicht →“: no foot leads to another
screen.*

- **„Kennzahlen des Portfolios“ M below a metric's minimum** draws the
  existing empty state, „nicht berechenbar“, and what the read had and
  needed („5 von 20 Beobachtungen“) on the line after the basis; an
  undefined risk-adjusted return says „undefiniert — Volatilität ist 0“.
  Each figure keeps its computation basis in the API payload and on the
  tile (the line and the ⓘ); `metrics_carry_no_verdict_test.exs` walks
  the M.

**Where the build differs from the boards** (each decided by its story,
its reason in its commit; plan D-4):

- „Abstand zum Hoch“: the bar's zero stands at the track's start in both
  arrangements, as board 02 draws it under 440 px (board 03 drew the
  grid's bar centred): a distance is never above zero, so a centred zero
  would leave half the track unused. Nine rows fit 462 × 448 px in Inter
  and in DejaVu Sans. XL keeps its table and draws no bar. „Kurse in
  EUR“ is said only where every listed high is in that currency, since
  the read gives each security its own.
- „Erholer nach Crashes“: **on the 12-column grid the columns stand side
  by side at every width** — an L at an 834 px window is 395 px (a
  359 px body), and its fixed height cannot hold two windows of seven one
  under the other; off the grid a body under 404 px stacks them, as
  rule 4 asks. In an L of 395 px with three windows a column is 109 px:
  each row keeps its figure on its name's line, the name at least 2 em,
  and in a column under 240 px the mark „mehrfach“ is an accent dot
  before the bar, its word in the tooltip and read aloud, so the bars of
  a column keep one length (the closing act; flip: „Wort statt Punkt“).
  „bis 3 Monate nach dem Tief des Fensters“ stands under an ended
  window's name, where board 03's XL draws it, so the columns' rows share
  their first line. Board 03 wrote „3 Monate ab dem eigenen Tief“, which
  names a span the ranking does not measure: it measures each own low to
  three months after the window's trough (the closing act's correctness
  hunter).
- „Kennzahlen des Portfolios“ M: the companions are named as the tab
  names the same figures, „Max. Rückgang“ and „Risikoadjustierte
  Rendite“, not the board's „Max. Drawdown“ and „Risikoadj. Rendite“, so
  one figure has one name (flip: „Begriffe wie im Board“).
- „Allokation und Drift“ L: the amount goes to the second line,
  right-aligned under Drift; the deeper rows' column is `minmax(9.5em,
  max-content)` in every class, so a large amount with its „EUR“ stays in
  its box and the name gives way. The 340 and 300 px rules of 2026-12-03
  („Left out, never cut“, item 4) and of 2026-12-09 hold on the grid
  only, where a 12-column tile can be that narrow.
- „Crashes im Vergleich“ L: two by two cells, since its first cell is a
  window's name with its dates; on the grid a narrow body still leaves
  „Erholt“, then the lowest, out whole, as the amendment of 2026-12-09
  says.
- „Abseits des Ziels“ L: a long name gives way with „…“ in every class
  and the drift bar takes the rest, 24 px at least.
- „Bitcoin-Zyklus“ XL: Sprint 38 K5's switch of the bands at a 560 px
  body stays; under a 440 px tile (a 323 px body at 393 px) they already
  stand over the cycle.

### The page sections' axes in the gutter *(Sprint 39 A1; the chart language, rules 4 and 5)*

The return chart of the section „Wertentwicklung“ (on „Bestände“, and as
a dashboard section) and the comparison of „Vergleich gegen einen
Snapshot“ (on „Snapshots“) set their axis in 9 px monospace inside the
SVG, and under 760 px of chart moved the values onto the plot. They now
read in the interface's type: `SecurityChart`, the one shared chart,
takes `axis: :gutter` beside its default `:svg`. With it the values are
HTML in a gutter at the plot's left, as wide as the widest, and the
dates under the plot, in ChartPlot's classes (`chart-plot__value`,
`chart-plot__date`, `chart-plot__sizer`), at `--chart-type` in
`--chart-text` with tabular figures; the SVG draws no text and is
stretched to the area between them (`preserveAspectRatio="none"`,
strokes non-scaling), so each value stands at its hairline's height. The
axis-break mark (I43) is HTML at the plot's lower left. The values are
the SVG axis' own ticks: no figure moved. Wealth's page and the security
page keep `:svg` and J5 A's axis. The section's levels „Kategorien“ and
„Wertpapiere“ in % (`StackedChart.lines/1`) are not on the language yet.

Off the grid (a dashboard under 720 px) the frame no longer keeps its
3:1: on a 360 px phone that left the plot 60 px high and its five values
over each other (the Sprint 39 closing act's design critic). There the
frame with its axis in the gutter is as high as the widgets' plots off
the grid, `--plot-off-grid` (56 % of its „Zeile“ item's width, 160 to
280 px), so two neighbouring values keep at least half a line between
them; on the grid it keeps 3:1. `chart_language.js` measures the gap at
every window, 360 px included.

### The gates

- **`test/browser/dashboard_widths.js`** (`dashboard_widths_test.exs`),
  the gate of the narrow classes, on „Überblick“ and four size dashboards
  that hold every kind in every grid size, in Inter and in DejaVu Sans:
  one column at 375, 393 and 440 px (each tile the full width and as high
  as its content, in the stored order, its one form and no compact form,
  nothing outside it, no plot's values across each other, nothing under
  12 px, 44 px targets, no sideways scroll); two units at 640 and 700 px
  and at 960 px beside the sidebar (the pairing checked against the
  walk's own pairing of the stored sizes); **one content**: for every
  sized tile the shown `data-slot`s, the figure's text, the rows, and
  each table column's and list row's figures are the same at 393, 700
  and 1200 px (48 tiles compared). Its attack mode draws each break and
  sees it named. Its list of tiles a later story would fix ends empty.
- **`test/browser/dashboard_lists.js`**: the lists' counts and their
  rules at 1200, 834, 760, 700 and 393 px and in a 288 px body —
  one ranking per switch position, halves one under the other under a
  404 px body, names on one line in cells of 120 px or more, „Abstand
  zum Hoch“ L's nine rows, „Erholer nach Crashes“' columns side by side
  or stacked.
- **`test/browser/chart_language.js`** at 700 × 900 and 393 × 852 too:
  the plot's height off the grid (rule 2), nothing beside a plot in a
  tile under 440 px, and on every plot no text over another and no axis
  value or date in the drawing area; the page sections' charts in a
  „Zeile“ item are measured by every rule a row's plot is.
- **`test/browser/dashboard_edit.js`**, mode „classes“: at 700 and
  393 px every sized tile whose kind takes more than one size shows its
  size switch, each size 44 px, no handle, ↑ and ↓; a size set changes
  the tile in place; the stored order reaches the grid.

## Amendment 2026-12-16 — A section in every width class, a widget's full size in place, a foot that leads nowhere else *(Sprint 41 N1 to N5 and F1 to F4, FR-60, #1598, idea I67; ADR-0062's amendment of 2026-12-13, point 1, and its additions of 2026-12-15, points 6 to 8; boards 02 A and 04 A of `mockups/ux-design-2026-12-13-sprint41/`, as adopted; plan D-1, D-6)*

Sprint 41 gave the sections („Zeile“) the rule the sizes have had since
2026-12-11 — one content in every width class —, gave every widget a
full size that opens where it stands, and took from every foot the link
that led to another screen. This amendment says what the build draws,
read from the code on the sprint branch: `PortfolixirWeb.Dashboard.Widget`
(`frame/1`, `full_key/1`, `full_item/1`, its menu),
`Portfolixir.Dashboards.Widgets.full_form/1`, `PortfolixirWeb.DashboardLive`,
the blocks `S41 N`, `S41 F2` and `S41 F4` of `priv/static/app.css`, and
the section widgets. The pin of Sprint 41 K1, the pinned period's drawn
mark, is written at its places (the period tag of 2026-11-21, the
anatomy's item 2 of 2026-11-26). How the full size is opened and left is
EXPERIENCE.md's amendment of the same day. **Where the build and boards
02 or 04 differ, the build is named below and the code is the truth.** No
figure moved: every figure is the kind's own read, nothing stored
changed, and the API gained one additive field, the catalogue's
`full_form` (plan D-6).

**It replaces**, each marked „*Replaced by the amendment of
2026-12-16*“ at its place:

- of 2026-11-21, the body's last sentence as amended on 2026-12-11 (the
  frame draws a compact form for a section), the footer's way on to „Ganze
  Ansicht →“ or the source screen, and the compact type floor's „a
  section's compact form keeps it“;
- of 2026-11-25, the families' row `full`, „its own page“;
- of 2026-11-26, the anatomy's item 7 (one link at the right, named for
  its target), „Kind by kind“'s „In Vermögen →“ for „Gesamtwert“,
  „Zeile“'s „Its compact form is the section's own narrow layout“, and
  the section widget's „Ganze Ansicht →“ to the screen;
- of 2026-12-03, the content table's „`full` (a page of its own)“ and
  „its own narrow layout on a phone“, and every footer cell that names a
  link to another screen;
- of 2026-12-09, the large tiles' footer cells that name such a link;
- of 2026-12-11, „What stays: a section („Zeile“, „Ganz“) keeps its
  narrow form“, and the three tiles' footer cells that name such a link.

It **amends** the anatomy's item 1 of 2026-11-26: the head holds
„Vergrößern“ before ⋯ (below).

### A section in the narrow classes *(board 02 A; ADR-0062's amendment of 2026-12-13, point 1; Sprint 41 N2 to N5; the block `S41 N` of `app.css`)*

- **One form in every class.** Under a 720 px dashboard a section draws
  `.widget__wide`, the form the grid draws, as a sized tile has since
  2026-12-11. The frame has no `:compact` slot and draws no
  `.widget__compact`, no kind hands it one, and no rule of `app.css` names
  `.widget__compact` or `[data-form="compact"]`. The form is as wide as
  its tile (`grid-template-columns: minmax(0, 1fr)`), so a part opened
  under a plot never widens the plot past the tile.
- **No column, row or figure** a section shows on the grid is left out in
  another class, and nothing in its tile scrolls sideways. A list shows
  the rows it shows on the grid, and „Alle n anzeigen“ acts the same in
  every class; „Daten als Tabelle“, once opened, follows the table rule
  below. **There is no short form.**
- **A table in a section tile under 440 px is rows** (board 02's rule 1).
  A section is the dashboard's whole width in both narrow classes, so its
  tile is under 440 px exactly where the dashboard's box is under 442 px
  (`@container dashboard (width < 442px)`, the grid's hairline a side). A
  table that opts in with `data-rows` keeps its markup; each of its rows
  is drawn as:
  1. **the first line**: the name — the row's first cell, or the cell
     marked `data-name` where the column picker sets the columns
     („Positionen“) — at 16 px, wrapping between its words and never
     inside one: it is at least its longest word wide, and a leading cell
     that does not fit beside it goes to the next line, still at the
     right (the S41 closing act, design critic, finding 2: „24.09.202 /
     6“, „USD Settlemen / t“) — and at its
     right end the leading cell, marked `data-lead`, 16 px, weight 600:
     the figure the table leads with, or its status mark where it leads
     with one („Eigene Regeln“); a leading figure whose meaning the row
     does not say names itself as its head did, muted before it
     (`data-lead-label`: „TTWROR“, „Eingefrorener Wert“; the S41
     closing act); a signed figure, the lead or a pair's value
     („Veränd.“), keeps its sign's colour, as in the table (DESIGN.md →
     Colors; the S41 closing act, design critic, finding 1);
  2. **the pairs**: every cell marked `data-label="‹Spalte›"` on the lines
     under the first, the column's name muted before its value, 15 px,
     each pair whole, as many lines as they need; a pair wider than its
     line (a long user-entered name: a benchmark's full name as its
     label, a category's as its value) wraps within itself, its label
     between its words, while the figure after the label stays unbroken
     (the S41 closing act). A cell with
     `data-label=""` stands among the pairs without a name, where its
     value names itself (the asset class and the value of „Größte
     Einzelpositionen“, a crash window's kind, a snapshot's scope); a cell
     that names nothing, a description, takes a line of its own; a cell
     across the table (`colspan`: „Alle n anzeigen“, a group's head) runs
     across the row; a cell's note („Handelspreis · 03.03.2025“ under
     „Kurs“, „ohne Wechselkurs · …“ under „Marktwert“) stands under its
     pair's figure inside the row, wrapping between its words, never
     reaching left as the table lets it (the S41 closing act);
  3. **a dash alone**, a cell marked `data-none` („—“, the row has no
     value in that column), is not drawn and is not counted.

  A row is at least 44 px high with a hairline under it; the desk's
  pinned subject column (`.col-subject`, the drift) neither sticks nor
  draws its seam in a row or in the strip of controls (the S41 closing
  act, design critic, finding 3). **The table's
  head (`thead`) is hidden from sight under 440 px**, not from a screen
  reader: each pair names its column itself, as „Abstand zum Hoch“'s rows
  do since 2026-12-11. **A head that holds a control** (`data-controls`:
  the flat worklist's sort controls „Kategorie“, „Wert“ and „Drift“ with
  their ↑↓, the drift table's „Drift ⓘ“ with the drift basis' worked
  figure) **is a strip of its controls above the rows**, at the right over
  the leading figures, a hairline under it, each sort control a 44 px
  target; the column names beside them are hidden from sight only (the
  S41 closing act, group N, finding 1). From 440 px a
  section's table is a table again and fits its tile: its figures whole,
  a head wrapping between its words, never inside one („GE-WICH-T“,
  `hyphens: manual`); the flat worklist's „Kategorie“ keeps a
  category's swatch and name one label, the name wrapping beside the
  swatch, and on the grid (a dashboard of 720 px or more) it is 10 em
  wide at least, so „Global Core“ and „Nicht zugeordnet“ stand whole on
  one line and the security's name gives way first; in the two units
  the table's words fill the tile and a name wraps between its words
  (the S41 closing act, design critic, finding 4).
- **„Beitrag je Position“ is rows under a tile of 820 px**
  (`data-rows="wide"`, `@container dashboard (width < 822px)`): its German
  head and figures take 814 px, the width Wealth measured for its own
  rows, so it is rows on the grid's narrowest tiles too and scrolls
  sideways nowhere.
- **The tables that are rows, and what each leads with:**

| Section (`key`) | Table | `data-lead` | The pairs (`data-label`) |
|---|---|---|---|
| „Beitrag je Position“ (`contribution`) | Wealth's contribution table, `data-rows="wide"` | the contribution; the sum's row its sum | „Anfang“, „Flüsse“, „Erträge“, „Kosten“, „Ende“; the rows no position owns as rows, their dashes `data-none` |
| „Größte Einzelpositionen“ (`top_holdings`) | the holdings | the weight | the asset class, the value and the threshold mark, without names |
| „Eigene Regeln“ (`own_rules`) | the findings | the state mark | „Gemessen“, „Grenze“; the rule's words under its name |
| „Wertentwicklung“ (`performance`, „Zeile“) | „Daten als Tabelle“ | the period's return, named „TTWROR“ | „Anfang (EUR)“, „Ende (EUR)“, „Flüsse (EUR)“ in the base currency, as the head names them; each benchmark's return |
| „Wertentwicklung“ at „Kategorien“ and „Wertpapiere“ | the stack's legend table | the band's value (its share in the privacy mode) | „Anteil“, „Veränd.“ |
| „Wertentwicklung“, the % series at a level | the lines' legend | the line's return | — |
| „Allokation“ (`allocation`) | the drift table; the flat worklist | the drift (the actual weight where no plan steers) | „Wert“, „Ist“, „Soll“; a position's empty „Soll“, „Nicht zugeordnet“'s dashes, a drift that is a lone dash and cash's category `data-none` (the S41 closing act); a „Soll“ that tells a screen reader „kein Ziel“ stays |
| „Vergleich gegen einen Snapshot“ (`snapshot_comparison`) | the weekly table | the frozen value, named „Eingefrorener Wert“ | „Eingefrorene Rendite“, „Echte Rendite“ |
| „Snapshot-Liste“ (`snapshot_list`) | the snapshots | the as-of date | the scope, without a name |
| „Positionen“ (`positions`) | the positions | the market value, else the quantity where the value is not picked | the depot without a name, then every other picked column named by its head, in the picker's order |
| „Verrechnungskonten“ (`cash_accounts`) | the accounts | the balance and its currency | — |
| „Crashes“ (`crash_section`) | the windows | the decline | „Hoch“, „Tief“, „Erholt“, „Lücke, Tage“, the kind |
| „Anlageklassen-Obergrenzen“ (`asset_class_limits`) | the correlations | the correlation | „Beobachtungen“ |

- **„Kennzahlen“ (`wealth_key_figures`) under 440 px**: its three returns
  one under the other, each its label over its figure, a hairline between
  them; the value bridge wraps between its terms, whole: Anfang +
  Nettoflüsse + Ergebnis = heute, and the multiple. Its returns are
  coloured by the percent as displayed (#1149's rule): a TTWROR of
  +0.04 % reads „+0,0%“ and stays uncoloured.
- **A section's own controls are 44 px each way** in both narrow classes,
  as a tile's: a select, a small button, a column's ⓘ, a data note's
  action, a row's name that picks it, „Alle Kennzahlen → Bestände“, „Im
  Depot ansehen →“, „Fenster bearbeiten →“. Only the targets grow.
- **The phone's floor of 12 px** reaches what a tab draws smaller: a late
  benchmark's „ab 13.08.2026“ in „Daten als Tabelle“, the contribution
  table's marks and the head of its rows no position owns, and the flat
  worklist's rebalancing hint where it is a table (the S41 closing act).

### A plot runs across the width, its table under it *(board 04 A; ADR-0062's addition of 2026-12-15, point 6; Sprint 41 F3)*

- **The section „Wertentwicklung“ at the levels „Kategorien“ and
  „Wertpapiere“** sets its table under its plot in every class, the full
  size included; it stood beside the plot where the figure was 900 px wide
  or more. Plot and table each take the figure's whole width
  (`.stack-figure__body`, one column, the container its height reads).
- **The stacked plot's height** is
  `max(clamp(160px, 56%, 280px), min(35%, 480px))` of its width (in
  `app.css` with `cqi`): 35 % of its width, at least the narrow rule's
  height of 2026-12-10 (56 % of the width, 160 to 280 px) and at most
  480 px. On the review seed: 310 px at a 1200 px window, 280 px at 700,
  181 px at 393.
- **The table** is a table from a 440 px tile and rows under it (above):
  each band its name and value on one line, „Anteil“ and „Veränd.“ as
  pairs, as board 04 draws the full size at 393 px.
- **The XL tile on the grid keeps its table beside its plot**
  (`.performance-xl`, unchanged; „XL auch“ flips it).
- Wealth's page draws the same `StackedChart.figure/1` and `lines/1`; it
  keeps its own arrangement, and `data-rows` has no effect outside a
  dashboard section.

### The head's „Vergrößern“ *(board 04 A; ADR-0062's addition of 2026-12-15, point 6; Sprint 41 F2; the block `S41 F2` of `app.css`)*

- **In the head of every item that is not a „Zeile“**, before ⋯: a link
  drawn with the icon set's `:maximize` (`AppShell.icon/1`, 16 px),
  named for its widget („„Gesamtwert“ vergrößern“, as its label and its
  tooltip), `.widget__full`. A „Zeile“ is its full size already and draws
  none. Never in the edit mode.
- **Drawn as ⋯ is**: muted until hovered, 24 × 24 px on the 12-column
  grid, a 44 px target under a coarse pointer and in both narrow classes;
  its focus ring the accent's 2 px.
- **Where the head has no room, ⋯'s first entry is „Vergrößern“** and the
  icon yields: an S tile's head on the 12-column grid (its title's line
  holds 141 px; with the icon it needs 155 to 185 px in Inter and DejaVu
  Sans: „Tops und Flops“, „Gesamtwert“, „Abseits des Ziels“), and, under a
  coarse pointer, a head with a switch on the grid (the window of „Tops
  und Flops“, the universe of „Crashes im Vergleich“), which leaves no
  room for a second 44 px target. The entry stands in the menu of every S
  and of every head with a switch; the icon shows wherever the head holds
  it.
- **At the full size the head holds „Verkleinern“** in its place: the
  icon set's `:minimize`, named „„Gesamtwert“ verkleinern“, drawn the
  same way.

### The full size *(board 04 A; ADR-0062's addition of 2026-12-15, point 6; Sprint 41 F1 to F3)*

- **What it draws: the kind's full form** (`Widgets.full_form/1`): its
  „Zeile“ (`row`) where it registers one, else its largest grid size;
  always one of its registered sizes, never `full`. „Wertentwicklung“,
  „Verkaufsrückblick“, „Beitrag je Position“, „Kennzahlen des
  Portfolios“, „Klumpenrisiko“, „Kennzahlen“ and „Verrechnungskonten“
  open their section; „Gesamtwert“, „Datenqualität“, „Abseits des
  Ziels“, „Tops und Flops“, „Allokation und Drift“ and „Crashes im
  Vergleich“ their L; „Bitcoin-Zyklus“, „Abstand zum Hoch“, „Crash-Chart“
  and „Erholer nach Crashes“ their XL; „Fällig“ and „Snapshots“ their M.
  The catalogue answers it per kind in `full_form`.
- **Where it stands** (`Widget.full_item/1`): the item alone in the
  dashboard's surface, at its first column and row, over the 12 columns
  (`w: 12`), its rows the full form's; its index, id suffix, scope and
  settings kept, so it reads under the dashboard's period and view what
  its tile read, a pinned period still pinned and marked. The frame is
  marked `.is-full` and `data-full`, the grid `data-full` with the item's
  key. Its address is `?full=<kind><n>` (`Widget.full_key/1`: the kind and
  its id suffix, `performance`, `performance-2`).
- **Where it starts.** A full form with switches of its own opens at what
  the tile drew: „Wertentwicklung nach Kategorien“ (`performance` XL) opens
  its section at the level „Kategorien“ and the series „Wert (EUR)“
  (`section_start`); any other tile opens its section as a „Zeile“ opens.
  A level or a series picked at the full size is kept while it is open,
  never stored.
- **How a sized full form is arranged** (an L, an XL, an M; F3): as its
  size is in the one column, across the width: on one grid row with the
  `auto` track a „Zeile“ takes (`grid_rows/1`), so the tile is as high as
  its content and nothing is cut; its parts one under another, the one
  column's content and no more (the XL's line leaves out the last close,
  as the one column does); an L or XL plot
  `max(clamp(160px, 56%, 280px), min(35%, 480px))` of the tile's width
  high (323 px at 1200, 201 px at 393). „Tops und Flops“ L stacks
  „Höchste“ over „Niedrigste“; „Bitcoin-Zyklus“ XL sets its bands over
  its plot. The tables stay tables at the full width. The shared lines'
  subgrid leaves a full item out, as it leaves out a „Zeile“. The XL tile
  on the grid is unchanged: every rule names `.is-full`.
- **In the narrow classes** the full size is the one column's tile, as
  high as its content, drawn by the rules of 2026-12-11 and the section's
  rules above.

### The foot leads nowhere else *(board 04 A; ADR-0062's addition of 2026-12-15, point 7; Sprint 41 F4)*

- **The footer** holds the scope at the left, a warning or a note as one
  line above it, and **at the right a link only where it leads to a form
  or a worklist**, named for what is done there. The frame's attributes are
  `action_href`, `action_label` and `action_role` (they were
  `full_href`, `full_label` and `full_role`).
- **The five links that stay**, each registered with its reason in
  `test/invariants/widget_foot_links_test.exs`:

| Link | Kind | Leads to |
|---|---|---|
| „Ziele bearbeiten →“ | „Allokation und Drift“ (`allocation_drift`) | Wealth's tab „Allokation & Ziele“ (`/portfolio?tab=allocation`) |
| „Regeln bearbeiten →“ | „Eigene Regeln“ (`own_rules`) | the Risk tab in the widget's view (`/risk`), where a rule is made and changed |
| „Neuer Snapshot →“ | „Snapshot-Liste“ (`snapshot_list`); „Snapshots“ (`snapshots`) with no snapshot yet | the Snapshots page (`/snapshots`), where a snapshot is made |
| „Vergleichen →“ | „Snapshots“ (`snapshots`) | the Snapshots page at the latest snapshot (`/snapshots?snapshot=<id>`) |
| „Wertpapiere prüfen →“ | „Datenqualität“ (`data_quality`) | the securities list of the held ones (`/securities?holding=held`) |

- **Gone from every foot**: „Ganze Ansicht →“, „In Vermögen →“, „Alle
  Fenster →“, „Alle Trades →“, „Wertpapiere →“ and „Zu den Snapshots →“
  (which, with no snapshot yet, says „Neuer Snapshot →“, the form it led
  to). „Vergrößern“ shows more in place.
- **A row keeps its link to its security**, and „Gesamtwert“'s figure its
  link to Wealth with the period. **„Bitcoin-Zyklus“**, whose foot was its
  one way to its security, links the security's name in its line to the
  chart with the cycles on (`data-role="cycle-security"`), a 44 px target
  in both narrow classes.
- **A note that pointed at a removed link names its page**:
  „Verkaufsrückblick“'s exclusion note ends „Das Nachladen der
  Wechselkurse steht unter „Trades“ im Cashflow“, the facet's label
  (corrected in the closing act: the facet says „Trades“, not „Alle
  Trades“); „Tops und Flops“' ⓘ line naming Wealth's other view stays.

### Where the build differs from the boards *(each decided by its story, its reason in its commit; plan D-4)*

- **The icon yields to ⋯'s first entry** where the head has no room
  (above); board 04 draws the icon in every head.
- **The TTWROR lines** (the % series at a level) keep their drawn 3:1, a
  picture whose axis text scales with it: at 393 px they are 108 px high,
  under the narrow rule's 160 px.
- **The table's head is hidden from sight under 440 px**, kept for a
  screen reader, and a head with a control is a strip of its controls
  (the S41 closing act, group N, finding 1; board 02 draws no table with
  a control in its head): each pair's name is its generated label.
- **The leading cell of a table the board does not draw** is the figure
  the table exists for (a period's return, a category's drift, a week's
  frozen value, a snapshot's as-of date); the other columns follow as
  pairs in the table's order. „Eigene Regeln“ keeps the rule's words under
  its name (the board draws them last; the words live in the name's
  cell). „Größte Einzelpositionen“' pairs carry no name, as the board
  draws them. „Positionen“' third line is the picked columns' pairs, in
  the picker's order after the depot.

### The gates

- **`test/browser/dashboard_widths.js`** (`dashboard_widths_test.exs`),
  mode „sections“: every section („Zeile“) of the five starters, stored
  as the boot stores them, at 393, 700 and 1200 px in Inter and in DejaVu
  Sans, every disclosure of its body opened, held against its read at
  1200 px: the same slots, the same figures, the same rows, the same
  cells per table column and every control of its body shown and visible
  (the S41 closing act; „Allokation & Ziele“ read again with its flat
  worklist, „Bestände“ with „Kurs“ and „Marktwert“ picked in
  „Positionen“; at 393 px a long synthetic name set in each section
  table's pairs stays in its pair and its tile); at 393 and 700 px
  nothing scrolls sideways or
  leaves its tile, no text under 12 px, every target 44 px, no head's word
  broken; at 834 px nothing in a tile scrolls sideways. 16 sections, none
  excused, no baseline. It reads „Bestände“ again at each level of
  „Wertentwicklung“ (the table under the plot, both the figure's width,
  the plot's height by its rule) at 393, 700, 834, 1200 and 1440 px, and
  counts „Vergrößern“ among a tile's 44 px targets in the narrow classes.
  Its attacks hide a column, drop a row, scroll a table, hide a control
  of a section's body and set the table beside its plot, and see each
  named.
- **`test/browser/dashboard_widths.js`**, mode „full“ (Sprint 41 F5):
  every full size the five starters offer, eleven, opened from the address
  its „Vergrößern“ links to, at 393, 700, 834 and 1200 px in both fonts,
  every disclosure opened: the same slots, figures, rows and cells per
  column at every width; nothing leaves the tile, is cut or scrolls
  sideways; the stacked plot's table under the plot; an L or XL plot at
  the full size's height; in the narrow classes the text floor and the
  44 px targets, „Verkleinern“ included. It names how many it opened and
  compared. Its attacks cap a full size's height, flatten a plot, set a
  table beside its plot and drop a figure at one width, and see each
  named.
- **`test/browser/section_rows.js`** (`section_rows_test.exs`; the S41
  closing act, design critic): mode „colours“, on the four section
  starters, „Wertentwicklung“ at both levels (the section and the full
  size) and the flat worklist, every row-form cell with a sign class has
  at 393 px the colour it has at 1200 px; its attack draws the rows in
  the text colour and sees it named. Mode „words“: at 393 px in Inter
  and DejaVu Sans no word of a row's name lies on two lines (a break
  after a hyphen or a slash is one between parts); its attack squeezes
  the names to 48 px and sees a broken word named. Mode „seams“: at
  393 px no cell of a row or of its strip of controls draws a shadow or
  sticks; its attack draws a line left of every lead and sees it
  named. Mode „category“: the flat worklist as a table at 700 and
  834 px in both fonts, every swatch on its name's first line, and at
  834 px a name of one or two words up to 16 characters on one line; its attack
  sets the swatch on a line of its own and squeezes the column, and sees
  both named. Mode „focus“: every full size „Überblick“ offers, eleven,
  opened from its address at 1200 and 393 px, has the focus on its
  „Verkleinern“ once its reads landed; its attack takes the focus away
  and sees it named. Mode „agent_mark“: at 390 and 393 px in both fonts
  the agent's mark („· Agent“, `.author-mark`, one piece with its space)
  stands on the line of the word before it; its attack sets it on a line
  of its own and sees it named.
- **`test/invariants/no_compact_form_test.exs`**: no registered kind, in
  any size a layout takes, draws a compact form; no file of the web layer
  hands the frame a `<:compact` slot; no rule of `app.css` names one.
- **`test/invariants/widget_foot_links_test.exs`**: every foot link the
  web layer passes is registered with its reason, and every registered
  one is still passed.
- **`test/portfolixir_web/live/dashboard_full_size_test.exs`**: „Vergrößern“
  opens the item alone in its full form, „Verkleinern“ and Esc return,
  an unknown key or a „Zeile“ opens the dashboard as it is, the edit mode
  and a template; „Wertentwicklung nach Kategorien“ opens at its level and
  series. **`dashboard_section_one_form_test.exs`** holds the sections'
  one form and their `data-rows`.
- **`test/browser/widget_anatomy.js`** holds „Vergrößern“ on the title's
  line; **`dashboard_edit.js`**, **`dashboard_lines.js`** and
  **`cycle_card.js`** ran green on the changed heads and feet.
