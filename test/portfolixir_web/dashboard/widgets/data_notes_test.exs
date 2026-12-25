defmodule PortfolixirWeb.Dashboard.Widgets.DataNotesTest do
  # The section „Datenhinweise“, drawn without a page from its findings. That
  # Wealth finds a bond on two scales, and draws its notes in German, is
  # test/portfolixir_web/live/bond_master_data_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2]

  alias PortfolixirWeb.Dashboard.Widgets.DataNotes

  defp finding(id, name, direction, close, price, class \\ "bond") do
    %{
      security_id: id,
      name: name,
      direction: direction,
      effective_asset_class: class,
      latest_quote: %{close: Decimal.new(close)},
      last_unit_scale_booking: %{price: Decimal.new(price)}
    }
  end

  # User story (closing act of Sprint 19 PR α, UAT):
  # As the operator reading a two-scales note that names several bonds,
  # I want one space between the entries and each link ending at the name,
  # so that the note reads "… 0,985) Ostsee …" rather than running the
  # entries together, and no underline runs over a trailing space.
  #
  # Acceptance criteria:
  # - The entries, rendered as the page sends them, are separated by one
  #   space outside them: an entry is an inline block, whose own edge
  #   whitespace does not render. (The test DOM drops whitespace-only text,
  #   so this reads the raw render.)
  # - Each link's text is the name alone; the first entry has no space
  #   before it.
  test "two-scales entries are set apart by one space, each link ending at the name" do
    assigns = %{
      findings: [
        finding(1, "Kestrel Anleihe 2030 2,75%", :forward, "97.25", "0.985"),
        finding(2, "Ostsee Logistik", :forward, "99.1", "0.991")
      ]
    }

    html =
      rendered_to_string(
        ~H|<DataNotes.two_scales_entries findings={@findings} tab="transactions" />|
      )

    assert html =~ ~r{\)\s*</span> <span class="dq-negative-entry">}
    assert [_first, _second] = Regex.scan(~r{<span class="dq-negative-entry">}, html)
    refute html =~ ~r{^\s}
    assert html =~ ~r{<a [^>]*>Kestrel Anleihe 2030 2,75%</a>}
    assert html =~ ~r{<a [^>]*>Ostsee Logistik</a>}
  end

  # User story (#1068, D-15, review):
  # As the operator whose bonds may be priced on two scales either way,
  # I want each direction to have its own note with its own consequence and
  # remedy, and a bond without an asset class marked in either,
  # so that a bond counting a hundredfold too low is not told to be too high.
  #
  # Acceptance criteria:
  # - The forward note counts too high and links to the bookings, the
  #   reverse note too low and to the stored quotes; one bond reads in the
  #   singular.
  # - Only a bond without a class carries the "no asset class" badge.
  test "each direction of two scales has its note, in English" do
    for {row, finding, note, sentence, entry, href, badges} <- [
          {"forward", finding(7, "Kestrel Anleihe 2030 2,75%", :forward, "97.25", "0.985"),
           "dq-two-scales",
           "One bond is priced on two scales (quotes around 100, booked price per unit around 1) " <>
             "and counts a hundred times too high in the totals; the return does not show it. " <>
             "Check the quantity of its bookings against the nominal on the statement:",
           "Kestrel Anleihe 2030 2,75% (quote 97.25 · price per unit 0.985)",
           "/securities/7?tab=transactions", 0},
          {"reverse, without a class",
           finding(8, "Ostsee Hafen 3% 2031", :reverse, "0.981", "98.40", nil),
           "dq-two-scales-reverse",
           "One bond is priced on two scales (quotes around 1, booked price per unit around 100) " <>
             "and counts a hundred times too low in the totals. Check its stored quotes — " <>
             "a quote around 1 is not a percent of face:",
           "Ostsee Hafen 3% 2031 no asset class (quote 0.981 · price per unit 98.4)",
           "/securities/8?tab=quotes", 1}
        ] do
      assigns = %{f: findings(two_scales: [finding])}
      html = rendered_to_string(~H"<DataNotes.notes f={@f} />")

      reading = text(html, "[data-role='#{note}']")
      assert reading =~ sentence, row
      assert reading =~ entry, row

      links = html |> document() |> Floki.find("[data-role='#{note}'] a[href='#{href}']")
      assert length(links) == 1, row

      unclassed = "[data-role^='dq-two-scales'] .badge.badge--neutral"
      assert html |> document() |> Floki.find(unclassed) |> length() == badges, row

      assert html |> document() |> Floki.find("[data-role='dq-notes'] .data-note") |> length() ==
               1
    end
  end

  # The notes' findings where the section read nothing but `given`.
  defp findings(given) do
    %{valuation: nil, analysis: nil, negative: nil}
    |> Map.merge(Map.new(given))
    |> DataNotes.findings()
  end
end
