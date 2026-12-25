defmodule PortfolixirWeb.Browser.ImportPreviewAmountsTest do
  # The Imports page as it is laid out and worked by keyboard, at 1200 and
  # 390 px in a real browser. LiveViewTest lays nothing out and moves no
  # focus, so the file boots the endpoint once and drops three files on the
  # page in Chromium through `import_preview_amounts.js` with Playwright;
  # each case reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      deposit: 3,
      deposit: 4,
      interest: 3,
      interest: 4,
      json: 1,
      num: 1,
      old_reading: 1,
      preview!: 1,
      purchase: 4,
      purchase: 5
    ]

  import Portfolixir.StoredRows, only: [store_cash!: 2]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 1, assign!: 2, buy!: 2, category!: 2, portfolio!: 1, tree!: 1]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Ledger

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("import_preview_amounts.js", __DIR__)

  # A long account name, one long compound word in it, and a 13-digit
  # deposit: the widest figures and the longest name the walk can seed.
  @long_name "Gemeinschaftsverrechnungskonto Beispielbank Hauptfiliale Musterstadt"

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)
    base_url = serve!()
    world!()

    args = %{
      base_url: base_url,
      locales: locales(),
      account: @long_name,
      files: %{amounts: amounts(), correction: history("15:31"), picker: securities()}
    }

    %{found: run!(@script, args)}
  end

  # User story (N-03; #909, #1044, #1140; boards
  # ux-design-2026-12-04-sprint35/01 A, ux-design-2026-10-07/01-import-preview):
  # As the operator reading what an import books, at my desk and on my
  # phone, in the app's Inter or in a fallback font,
  # I want every figure, label and warning inside its box and at its full
  # width,
  # so that a 13-digit misread deposit, a long account name and a refused
  # row stay readable instead of running off the page.
  #
  # Acceptance criteria (a 13-digit deposit, two kinds in two currencies, a
  # long account name, a refused row), in Inter and in DejaVu Sans:
  # - At both widths the page never scrolls sideways, no cell's content
  #   overflows its cell, and each account line, its figure included,
  #   stays inside its mapping row's name cell.
  # - Every cell of a kind's rows has one background, the next kind's
  #   another, and each figure of the table and of the account lines changes
  #   its colour while it is counted again.
  # - 1200 px: the table fits its frame and does not scroll. 390 px: it
  #   scrolls inside its own frame; scrolled to its end, the kind column
  #   still stands at the frame's left edge and is the element drawn there,
  #   and the last column ends inside the frame.
  # - "Verrechnungskonten" stays inside its summary card, and a card too
  #   narrow for the word breaks it at its joint.
  # - The refused rows read at the note's 12 px; at 390 px their note's body
  #   takes the note's full width, under its word, and each mapping row
  #   stands in one column.
  test "the amounts, the cards and the mapping rows keep to their boxes", %{found: found} do
    assert found["amounts"] == []
  end

  # User story (UX-DR27, ADR-0053 §6; #1130, #1168; boards
  # ux-design-2026-10-04/09-import-correction A and
  # ux-design-2026-10-09/07-imports):
  # As the operator dropping an export again, at my desk and on my phone,
  # I want the bookings with another amount as a table that wraps, or as rows
  # of two lines, and their confirm as a narrow dialog or a sheet,
  # so that no figure is pushed out of view and the correction reads and
  # confirms at 390 px as the booking delete does.
  #
  # Acceptance criteria, in Inter and in DejaVu Sans:
  # - 1200 px: the table fills its frame and does not scroll; a depot that
  #   asks for no cash account takes the cash rows' columns; the dialog is at
  #   most 460 px wide.
  # - 390 px: the rows of two lines stand in the table's place, a line's
  #   state spans its row, and each note's body takes the note's full width;
  #   the dialog is a sheet on the bottom edge, as wide as the screen, its
  #   confirm above "Cancel".
  # - A line's state reads at 12 px and muted, a line the confirm leaves in
  #   the text colour.
  test "the section of other amounts and its dialog fit the desk and the phone", %{found: found} do
    assert found["correction"] == []
  end

  # User story (H45, #1342; #1181; boards
  # ux-design-2026-10-27/02-imports-mapping, Q1 B, and
  # ux-design-2026-10-09/07-imports ⑨):
  # As the operator mapping a security with the keyboard,
  # I want the focus in the search field when the picker opens and on
  # "Change…" once I picked, and the cards browsed without choosing one,
  # so that I never lose my place to the page's top and can look at every
  # card before I pick.
  #
  # Acceptance criteria:
  # - Nothing in the step takes the focus before I open a picker, and the
  #   list the picker stands in stays open while I search and pick.
  # - In a picker and among a decision's candidates, the arrow keys, Home and
  #   End move the focus from card to card, over either end, and check none;
  #   Enter picks the focused card. Neither there nor in the search field does
  #   Enter confirm the import.
  # - The search's status adds no row to the picker at rest and with only its
  #   count; the line that says the list is cut takes a row of its own.
  # - 390 px: the note of a name two accounts carry takes its full width.
  # - The done page's second action is drawn as an outline, its border and no
  #   fill, as tall as the primary beside it, and takes the house's hover. The
  #   same outline on a `.button`, Tax's "Cancel", keeps that button's size.
  test "the security picker keeps the keyboard's place", %{found: found} do
    assert found["picker"] == []
  end

  # --- the files -----------------------------------------------------------------

  defp amounts do
    fund = %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}
    usd = %{"currency" => "USD"}

    json([
      deposit(@long_name, "1234567890123.45", "2025-01-02"),
      deposit(@long_name, "2000.00", "2025-01-05"),
      deposit("US-Konto", "50.00", "2025-01-05", usd),
      purchase({"Depot Beispiel", @long_name}, fund, {"20", "1502.50"}, "2025-01-14", %{
        "units" => [unit("FEE", "2.50")]
      }),
      deposit(@long_name, "500.00", "2025-03-01", %{"type" => "REMOVAL"}),
      interest(@long_name, "3.00", "2025-03-31"),
      interest("US-Konto", "12.40", "2025-03-31", usd),
      deposit(@long_name, "1.00", "2025-04-01", %{"type" => "MYSTERY_KIND"})
    ])
  end

  # The history the world holds. Its sale is written at `time`; its last
  # account is one no stored booking knows.
  defp history(time, more \\ [deposit("Sparbuch", "10.00", "2026-06-20")]) do
    fund = %{"name" => "Arbolia Beteiligungsgesellschaft Musterstadt", "currency" => "EUR"}
    accounts = {"Depot Muster", "Girokonto"}

    json([
      deposit("Girokonto", "1100.00", "2026-03-02"),
      purchase(accounts, fund, {"20", "200.00"}, "2026-03-03"),
      deposit("Girokonto", "9.13", "2026-05-15", %{"type" => "DIVIDEND", "security" => fund}),
      purchase(accounts, fund, {"10", "120.00"}, "2026-06-15", %{
        "type" => "SALE",
        "time" => time,
        "units" => [unit("FEE", "5.00"), unit("TAX", "-25.00")]
      })
      | more
    ])
  end

  # A security the catalog holds under another name, and one two stored
  # securities share a WKN with, paid from an account whose name two carry.
  defp securities do
    accounts = {"Depot Zwei", "Zwilling"}

    json([
      purchase(accounts, eur(%{"name" => "Larkspur Holding AG"}), {"1", "10.00"}, "2026-01-15"),
      purchase(
        accounts,
        eur(%{"name" => "Brightwater SE", "wkn" => "BWU001"}),
        {"1", "10.00"},
        "2026-01-16"
      )
    ])
  end

  defp eur(security), do: Map.put(security, "currency", "EUR")
  defp unit(type, amount), do: %{"type" => type, "amount" => num(amount)}

  # --- the world -----------------------------------------------------------------

  # The history as an earlier import read it, its dividend changed by hand
  # since; a security with a category that no file names; two accounts of one
  # name; and the securities the picker finds, 26 of them with one word.
  defp world! do
    portfolio = portfolio!("Musterportfolio")
    "15:30" |> history([]) |> preview!() |> old_reading() |> apply!(portfolio)

    [dividend] =
      for %{type: "dividend"} = row <- Ledger.list_transactions(), do: row

    {:ok, _edited} =
      Ledger.update_transaction(Actor.owner_ui(), dividend, %{gross_amount: "9.20"})

    leftover = security!(%{name: "Leftover AG"})
    assign!(leftover, category!(tree!("Strategie"), "Kern"))
    buy!(Map.put(add_depot(portfolio), :portfolio, portfolio), leftover)

    for _twin <- 1..2, do: store_cash!(portfolio, "Zwilling")
    for _twin <- 1..2, do: security!(%{name: "Brightwater SE", wkn: "BWU001"})
    for name <- ["Larkspur Rail AG", "Larkspur Harbour AG"], do: security!(%{name: name})
    for n <- 11..36, do: security!(%{name: "Water Works #{n}"})
  end

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), Map.put(attrs, :currency_code, "EUR"))

    security
  end
end
