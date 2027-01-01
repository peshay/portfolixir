---
layout: docs
title: Import your first export
description: Bring your bookings from Portfolio Performance into Portfolixir, check what the import books, and confirm it.
lang: en
lang_en: /guides/first-import.html
lang_de: /de/guides/first-import.html
kind: guide
---

You keep your bookings in Portfolio Performance? Then you bring them over in
one go. Portfolixir shows you beforehand what it will book, books nothing
before you confirm, and books nothing twice, even when you import the same
file again later.

## What you need

- **A running Portfolixir you are logged in to.** If you do not have one
  yet, [install it first](/guides/install.html).
- **An export from Portfolio Performance as CSV or JSON.** Step 1 says how to
  make it. To try the import before you use your own data, the repository
  carries a synthetic demo export, `priv/demo/portfolio_performance_demo.json`:
  its accounts, securities and amounts are made up.

## Steps

1. **Export your bookings from Portfolio Performance.** Choose the format by
   what your bookings hold:

   - **CSV** reads Portfolio Performance's German export: German column
     names and type labels, and numbers written the German way (1.234,56).
     Switch Portfolio Performance to German before you export, and use its
     *All transactions* export, which writes each transfer once. The CSV has
     no currency column and no ISIN: every row is read as euros, and a
     security is found by its name alone.
   - **JSON v1** carries a currency per row and each security's ISIN, WKN
     and ticker. Use it for bookings in other currencies, or to have
     securities matched by ISIN.

   Save the file and drop it as it is. Opening it in a spreadsheet and
   saving it again often changes its encoding, and the import refuses such
   a file.
2. **Open the import page.** In the sidebar, under "Maintenance", choose
   "Transactions", then the tab "Import". The page is called "Imports"; its
   other tab, "History", lists the bookings.

   {% include screenshot.html name="guide-import-drop" alt="The Imports page with its empty drop field and the button to choose a file." caption="The drop field takes CSV or JSON v1 up to 20 MB. Nothing is saved before you confirm." %}
3. **Drop the file into the field**, or choose "Choose file" and pick it.
   Portfolixir reads the file into a preview and saves nothing yet. A file it
   cannot hold safely is refused as a whole, with the reason above the
   field (and its remedy where the app names one; the list at the end of
   this guide gives each), and the field takes the next file at once.
4. **Read the counts.** The "Preview" names the file's format and counts
   what the file holds: "Entries", "Securities", "Cash accounts" and
   "Depots". On an empty instance a line under the format says that the
   import creates the portfolio record *Default* (EUR) and books into it;
   that is expected. If some rows cannot be booked, a "Warnings" card counts
   them, and a note under the table of the next step lists each with its
   row number and the reason. The rest of the file still imports.
5. **Check the amounts the confirm will book.** Under
   "What the confirm books", a table has one row per kind of booking and
   currency, with the columns "Kind", "Count", "Sum" and "Largest amount". Each amount carries
   the sign with which it moves its account: a deposit or a sale brings cash
   in (+), a buy or a removal takes it out (−). A kind that moves no cash,
   such as a delivery, shows its count and a dash. Only the new bookings
   under the current mapping are counted, and amounts in two currencies are
   never added up. This is the place to catch a misread figure: a deposit of
   1,500,000.00 where you meant 1,500.00 stands out in its row's sum and
   largest amount.

   {% include screenshot.html name="guide-import-preview" alt="The preview of the demo export: four count cards and the table of amounts per kind of booking." caption="The preview counts what is new and shows the amounts the confirm books, per kind and currency." %}
6. **Map the cash accounts and depots.** First, if you like, give the
   accounts this import creates a tag under "Bucket tag for new accounts",
   so you find them later; leave "Bucket tag" empty if you do not need one.
   Below it, under "Cash accounts from the export" and
   "Depots from the export", each name from the file has a row with its
   count of bookings: how many are new, and how many are already
   imported. A cash account also says by how much its balance moves once
   you confirm ("Balance moves by"). On an empty instance each row already
   offers a new account under the file's name; keep it. On an instance that
   holds accounts, a name is matched to the account of the same name, or to
   the one that carried it before a rename. A row whose select reads
   "Decide…" waits for you: pick the account it belongs to, or a new one.
   A depot row also names the cash account its trades settle against; if
   it reads "Pick a cash account…", choose one. When you change a prefilled
   choice, a ticked "Remember this mapping" appears, so later imports map
   the name to that account by themselves; untick it to keep the choice to
   this import. Every change
   counts the preview again, so the table above and the rows always say
   what the import will do.
7. **Check the securities.** "Securities from the export" lists how each
   security of the file was found. Matches are summed up and say which
   identifier matched. Securities the import will create stay collapsed;
   open the list and use "Map elsewhere…" on a row to map it onto a security
   you already have. A decision (two securities share a name, or an
   identifier points elsewhere) blocks the import until you choose: the
   import never picks for you.
8. **Confirm the import.** Choose "Confirm import". The button reads
   "Importing…" while it runs, and the import books everything or nothing.
   "Import complete" then counts the created transactions and the skipped
   duplicates, and lists first any row it refused, with what to do about
   it. "View transactions" opens the history; "Import another file" brings
   back the drop field. If you change your mind before confirming,
   "Discard" leaves the preview and books nothing.
9. **Drop the same file again, if you like.** Each booking is recognised by
   its content, so a second import of the same file books nothing: the
   preview says all its entries are already imported, the table reads that
   the confirm books no new booking, and each account row reads *nothing to
   create*. What you set up after the first import, such as categories,
   targets, notes and the research log, stays as it is. A newer export of
   the same history books only the bookings that are new in it.
{: .doc-steps}

{% include callout.html text="A CSV number in English notation, such as 1,234.56 or 12.34, is refused as a row error instead of being read wrong. Write the file in German notation and drop it again." %}

## If something does not fit

- **The whole CSV is refused with missing columns** (*CSV missing columns:
  Datum, Typ, …*). Portfolio Performance ran in English when you exported.
  Switch it to German and export again.
- **The file is refused as not UTF-8.** A spreadsheet re-saved it. Export it
  again and drop the new file without opening it first.
- **The file is too large or names too many accounts.** Make smaller
  exports in Portfolio Performance, one per account or depot or one per
  year, and import them one after the other.
- **Single rows are listed as warnings.** Each says what is wrong with the
  row and how to book it instead; "Copy parser warnings" copies the list,
  so you can keep it with the export. The rest of the file is imported.
- **"Confirm import" waits.** A row still reads "Decide…", or a security
  asks for a decision; the line above the button names what is still to
  map.
- **You edited a booking in Portfolio Performance after importing it.** The
  edited booking counts as new and lands next to the old one. Remove or
  correct the old booking by hand.
- **You renamed an account in Portfolio Performance.** Its rows match no
  stored booking. If the file's other names have imported bookings, the
  account's row reads "Decide…"; if every row carries the new name, the
  row offers "+ Create new" with that name, and the table counts the whole
  history again. Either way, choose the account it was renamed from: the
  rows then read as already imported, and nothing is booked twice.

Every rule of the import, from refused rows to transfers and corrections, is
on the look-up page [Imports](/handbook/imports.html): see
[what a Portfolio Performance CSV requires](/handbook/imports.html#what-a-portfolio-performance-csv-requires),
[files and rows the preview refuses](/handbook/imports.html#files-and-rows-the-preview-refuses),
[what a re-import preserves](/handbook/imports.html#what-a-re-import-preserves)
and [security matching and the mapping step](/handbook/imports.html#security-matching-and-the-mapping-step).

## What comes next

- [Set targets and read the drift](/guides/targets.html): sort your
  securities into categories, give them target weights and see how far the
  portfolio is from them.
- [Connect your agent](/guides/connect-agent.html), so your agent reads the
  records you just imported.
- The look-up page [Holdings, performance & cash
  flow](/handbook/wealth.html) explains every figure
  the import fills in.
