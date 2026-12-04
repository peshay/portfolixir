# Sprint 35, the first slice: the import preview's amounts (P3)

D-4's first slice, photographed by the implementation session on
2026-12-04 from the branch at `f6feb86`, for the owner's look at the
running result (sprint workflow §2).

- **The data:** the review seed (`priv/demo/finding_surfaces_seed.exs`,
  `PORTFOLIXIR_BACKGROUND_FETCH=off`), then a synthetic Portfolio
  Performance CSV dropped on „Importe“ → „Import“: a deposit
  „1.500.000,00“ where 1.500,00 was meant, a second deposit, two buys and a
  removal, on the invented account „Girokonto Beispielbank“ and depot
  „Depot Beispiel“. Nothing describes a real person or portfolio.
- **The browser:** Playwright's `chromium-headless-shell` (build 1255, CI's),
  German, device scale 2, UTC. At 1200 × 900 the page is full; at 390 × 844
  the picture is the screen scrolled to the table, because the bottom bar
  is fixed. Reduced to 256 colours with Pillow.
- **`slice.js`** made the pictures: `node slice.js http://127.0.0.1:<port>
  <out dir> <csv>`.

| File | What it shows |
|---|---|
| `first-slice-1200-light.png`, `-dark.png` | The preview at the desk: the table „Was die Bestätigung bucht“, its basis line, and „Saldo bewegt sich um +1.499.195,00 EUR“ under the cash account's mapping row |
| `first-slice-390-light-table.png`, `-dark-table.png` | The table on a phone: it scrolls sideways inside its frame, and the kind column stays |
