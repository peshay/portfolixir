defmodule PortfolixirWeb.Securities.QuoteReleaseDialogTest do
  # The stretches the release dialog offers, drawn without its page (T-9;
  # board ux-design-2026-10-01/03-quote-release, pick G3-A ④). Opening,
  # refusing and releasing is securities_quote_release_live_test.exs. Every
  # name, close and date is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 3, put_quote!: 4]
  import PortfolixirWeb.PageHelpers, only: [texts: 2]

  alias PortfolixirWeb.Securities.QuoteReleaseDialog

  defp dialog(security, locale) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(QuoteReleaseDialog, id: "quote-release-dialog", security_id: security.id)
    end)
  end

  # User story:
  # As the operator of a security with many stretches of manual quotes, or a
  # single one,
  # I want the chips to say when they leave stretches out, and not to repeat
  # "All",
  # so that a prefilled date no chip shows is explained (closing act, γ D3,
  # n7).
  #
  # Acceptance criteria:
  # - Of seven stretches the five newest have a chip beside "All"; a sentence
  #   names the cut.
  # - A one-day stretch's chip names its day once.
  # - One stretch alone is "All" already: no second chip and no sentence.
  test "the chips are the five newest stretches, All first, and the cut is said" do
    many = create_security!(name: "Halvorsen Shipping Bond 2031", ticker: nil)

    # Two manual days at the start of each month and a provider's close after
    # them, which ends the stretch; the newest stretch is one day.
    for month <- 1..7 do
      put_quote!(many, Date.new!(2025, month, 1), "51.00")
      if month < 7, do: put_quote!(many, Date.new!(2025, month, 2), "51.00")
      put_quote!(many, Date.new!(2025, month, 15), "50.00", "portfolio_performance")
    end

    single = create_security!(name: "Northwind Utilities", ticker: nil)
    put_quote!(single, ~D[2025-04-01], "12.00")

    for {name, security, locale, chips, cut} <- [
          {"seven stretches, English", many, "en",
           ["All · 13", "2025-03-01 – 2025-03-02 · 2", "2025-04-01 – 2025-04-02 · 2"] ++
             ["2025-05-01 – 2025-05-02 · 2", "2025-06-01 – 2025-06-02 · 2", "2025-07-01 · 1"],
           ["The 5 newest of 7 stretches; “All” covers every one."]},
          {"seven stretches, German", many, "de",
           ["Alle · 13", "01.03.2025 – 02.03.2025 · 2", "01.04.2025 – 02.04.2025 · 2"] ++
             ["01.05.2025 – 02.05.2025 · 2", "01.06.2025 – 02.06.2025 · 2", "01.07.2025 · 1"],
           ["Die 5 neuesten von 7 Abschnitten; „Alle“ umfasst jeden."]},
          {"one stretch", single, "en", ["All · 1"], []}
        ] do
      html = dialog(security, locale)
      assert texts(html, "[data-role='release-stretches'] button.filter-chip") == chips, name
      assert texts(html, "[data-role='release-stretches-cut']") == cut, name
    end
  end
end
