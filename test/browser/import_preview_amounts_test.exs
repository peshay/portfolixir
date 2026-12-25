defmodule PortfolixirWeb.Browser.ImportPreviewAmountsTest do
  # The import preview's table „Was die Bestätigung bucht“ and each cash
  # account's „Saldo bewegt sich um …“ at 1200 and 390 px, in a real
  # browser, in Inter and in DejaVu Sans (Sprint 35 P3; the security triage
  # of 2026-11-11, N-03 and its D-3; board ux-design-2026-12-04-sprint35/01,
  # variant A; Sprint 34's process finding 1: the walk seeds a long name and
  # a long figure). LiveViewTest lays nothing out, so this test boots the
  # endpoint on a free loopback port and measures the preview in Chromium
  # through `import_preview_amounts.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use PortfolixirWeb.ConnCase, async: false

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("import_preview_amounts.js", __DIR__)

  # A long account name, one long compound word in it, and a 13-digit
  # deposit: the widest figures and the longest name the walk can seed.
  @long_name "Gemeinschaftsverrechnungskonto Beispielbank Hauptfiliale Musterstadt"

  setup do
    server =
      PortfolixirWeb.TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    %{base_url: "http://localhost:#{port}"}
  end

  # User story (N-03; board 01 A at the desk and at 390 px):
  # As the operator reading what an import books, at my desk and on my
  # phone, in the app's Inter or in a fallback font,
  # I want the table and the account line to keep every figure inside its
  # box, the table to scroll inside its own frame on the phone with the
  # kind column standing,
  # so that a 13-digit misread deposit and a long account name stay
  # readable instead of running off the page.
  #
  # Acceptance criteria (a 13-digit deposit, two kinds in two currencies, a
  # long account name), in Inter and in DejaVu Sans:
  # - At both widths the page never scrolls sideways, no cell's content
  #   overflows its cell, and each account line, its figure included,
  #   stays inside its mapping row's name cell.
  # - Every cell of a kind's rows has one background, the next kind's
  #   another (the closing act's design lens, D2), and each figure of the
  #   table and of the account lines changes its colour while it is counted
  #   again.
  # - 1200 px: the table fits its frame and does not scroll.
  # - 390 px: the table scrolls inside its own frame; scrolled to its end,
  #   the kind column still stands at the frame's left edge and is the
  #   element drawn there, and the last column ends inside the frame.
  test "the table and the account line at 1200 and 390 px, in both fonts", %{base_url: base_url} do
    args =
      Jason.encode!(%{
        url: base_url <> "/imports",
        file: %{name: "walk.json", type: "application/json", content: export()},
        account: @long_name
      })

    {output, status} = System.cmd("node", [@script, args], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result["ok"] == true, inspect(result)
  end

  defp export do
    Jason.encode!(%{
      "version" => 1,
      "transactions" => [
        cash("DEPOSIT", @long_name, "EUR", "1234567890123.45", "2025-01-02"),
        cash("DEPOSIT", @long_name, "EUR", "2000.00", "2025-01-05"),
        cash("DEPOSIT", "US-Konto", "USD", "50.00", "2025-01-05"),
        %{
          "type" => "PURCHASE",
          "account" => @long_name,
          "portfolio" => "Depot Beispiel",
          "date" => "2025-01-14",
          "time" => "10:00",
          "currency" => "EUR",
          "amount" => Jason.Fragment.new("1502.50"),
          "shares" => Jason.Fragment.new("20"),
          "security" => %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"},
          "units" => [%{"type" => "FEE", "amount" => Jason.Fragment.new("2.50")}]
        },
        cash("REMOVAL", @long_name, "EUR", "500.00", "2025-03-01"),
        cash("INTEREST", @long_name, "EUR", "3.00", "2025-03-31"),
        cash("INTEREST", "US-Konto", "USD", "12.40", "2025-03-31")
      ]
    })
  end

  defp cash(type, account, currency, amount, date) do
    %{
      "type" => type,
      "account" => account,
      "date" => date,
      "currency" => currency,
      "amount" => Jason.Fragment.new(amount)
    }
  end
end
