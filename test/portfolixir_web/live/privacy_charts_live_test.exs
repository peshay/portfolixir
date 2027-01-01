defmodule PortfolixirWeb.PrivacyChartsLiveTest do
  # Sprint 26 P2 (I22, FR-51; board 02 "charts in the privacy mode", look
  # C): while the mode is on, a euro axis becomes percent of the window's
  # start, built on the server (SecurityChart's percent view), the security
  # chart is held in its percent view, and no tooltip, title or payload
  # names an amount or a quantity. The walk over every page is
  # test/browser/privacy_leak_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures
  import Portfolixir.DashboardFixtures, only: [dashboard!: 3, item: 5]

  import PortfolixirWeb.PageHelpers,
    only: [chart_payload: 1, open: 2, settle: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias PortfolixirWeb.Format

  # A position bought at 42.10 with quotes over a window, a dividend of
  # 123.45, all in EUR.
  setup do
    # Inside the year the chart opens with, whatever the day is.
    bought = Date.add(Clock.today(), -80)
    world = base_world(name: "Privacy Charts")
    deposit!(world, "5000", Date.add(bought, -3))
    security = create_security!(name: "Chart Fixture AG", ticker: "CFX")
    buy!(world, security, quantity: "30", price: "42.10", date: bought)

    put_quotes!(security, [
      {bought, "42.10"},
      {Date.add(bought, 15), "44.55"},
      {Date.add(bought, 36), "47.80"},
      {Date.add(bought, 56), "46.25"}
    ])

    paid = Date.add(bought, 41)

    {:ok, _dividend} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        type: "dividend",
        portfolio_id: world.portfolio.id,
        security_id: security.id,
        cash_account_id: world.cash.id,
        gross_amount: "123.45",
        currency_code: "EUR",
        date: paid
      })

    {:ok, _tree} =
      Portfolixir.Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    %{security: security, paid: paid}
  end

  @section "#dashboard-performance-section"

  # The address of a dashboard of the section „Performance“ alone, opening as
  # `settings` keep it, over the view given.
  defp section!(settings, view_id \\ nil) do
    layout = [item("performance", "row", 1, 1, settings)]
    "/dashboards/#{dashboard!("Performance", layout, view_id).id}"
  end

  defp masked_conn, do: build_conn() |> put_preference_cookie("portfolixir_privacy", "on")

  defp axis_labels(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(".chart-axis-y")
    |> Enum.map(&String.trim(LazyHTML.text(&1)))
  end

  # A figure of the world standing as a number of its own, outside a row id:
  # in a link's query, in an attribute that names an id (a row's, or the
  # chart's own, which is a hash) and in a benchmark's `security:<id>`.
  defp leaked(html, figures) do
    html =
      Regex.replace(
        ~r/([?&;](?:amp;)?[a-z_]*(?:tree|category|id|view|portfolio)=|[ -]id="[a-z-]*|value="security:)[0-9a-f]+/,
        html,
        "\\1ID"
      )

    Enum.filter(figures, &Regex.match?(~r/(?<![\d.,])#{Regex.escape(&1)}(?!\d)/, html))
  end

  # User story (P2):
  # As the operator showing a security's chart in the privacy mode,
  # I want the chart held in its percent view and its trades without a
  # quantity or price,
  # so that the line still tells the story and no figure reaches the screen.
  #
  # Acceptance criteria:
  # - The "Percent" toggle is pressed and locked, titled "Always on in
  #   privacy mode"; the log scale is off and locked with it.
  # - Every axis label is a percentage; no payload point names a price.
  # - A trade's payload carries no quantity and no price, and its tooltip
  #   line keeps the kind and hides both figures.
  test "the security chart is held in its percent view and its trades name no figure", %{
    security: security
  } do
    {:ok, view, _html} = masked_conn() |> live("/securities/#{security.id}?tab=chart")
    html = render(view)

    toggle = view |> element("#toggle-percent-mode") |> render()
    assert toggle =~ ~s(aria-pressed="true")
    assert toggle =~ "disabled"
    assert toggle =~ "Always on in privacy mode"
    assert view |> element("#toggle-log") |> render() =~ "disabled"

    labels = axis_labels(html)
    assert labels != []
    assert Enum.all?(labels, &String.ends_with?(&1, "%")), inspect(labels)

    payload = chart_payload(html)

    assert Enum.all?(payload["points"], fn [_, display | _] -> String.ends_with?(display, "%") end)

    [trade] = payload["txs"]
    refute Map.has_key?(trade, "quantity")
    refute Map.has_key?(trade, "price")
    refute trade["label"] =~ ~r/\d/
    assert trade["label"] =~ "Buy"

    refute html =~ "42.10"
    refute html =~ "47.80"
  end

  # User story (P2):
  # As the operator reading „Performance“ in the privacy mode,
  # I want the value series in percent of the window's start, said to
  # include deposits,
  # so that I see its shape without its amount and do not take it for a
  # return.
  #
  # Acceptance criteria:
  # - The series' toggle reads "Value (%)".
  # - Its axis labels are percentages, a line under the chart says the
  #   value counts deposits and withdrawals, and each tooltip reads
  #   "TTWROR · Value +x%".
  # - The TTWROR series keeps its percent axis, and its tooltip's amount is
  #   the placeholder text.
  test "the value series is drawn in percent of the window's start" do
    view = open(masked_conn(), section!(%{"level" => "total"}))
    value = @section <> " button[phx-value-mode='value']"

    assert view |> element(value) |> render() =~ "Value (%)"

    ttwror = chart_payload(view)

    assert Enum.all?(ttwror["points"], fn [_, display | _] ->
             display =~ "· ••••" and not (display =~ ~r/\d{1,3}(,\d{3})*\.\d{2} EUR/)
           end)

    view |> element(value) |> render_click()
    settle(view)
    html = render(view)

    labels = texts(view, @section <> " [data-role='plot-value']")
    assert labels != [] and Enum.all?(labels, &String.ends_with?(&1, "%")), inspect(labels)
    assert html =~ "deposits and withdrawals included"

    value = chart_payload(html)
    assert Enum.all?(value["points"], fn [_, display | _] -> display =~ ~r/% · Value [+-]?\d/ end)
  end

  # User story (S6 lens, closing act of Sprint 28):
  # As the operator showing the value line in the privacy mode,
  # I want the line under it to say which day its percent axis starts from,
  # also where the value opens at zero or never leaves it,
  # so that no amount stands there as a percentage and I know what 100 % is.
  #
  # Acceptance criteria:
  # - A window that opens at 0 (a buy booked before its money) names the
  #   first day the value is above zero; one above zero on no day says the
  #   axis has no labels. The ticks themselves are
  #   components/security_chart_test.exs.
  # - Neither the page nor the tooltips name an amount of the world.
  test "the line under the value names the day its percent axis starts from" do
    start = Date.add(Clock.today(), -100)
    paid = Date.add(start, 2)

    table = [
      {"opens at zero", [{start, "100"}, {Date.add(start, 30), "110"}], "0", "5000",
       "shows the value in percent of the value on #{Format.date(paid)}, the first day it is above zero",
       ["-105.5%", "-75.3%", "-45.0%", "-14.8%", "+15.5%"], ~w(5,000 5000 5,500 5500)},
      {"above zero on no day", [{start, "100"}], "200", nil,
       "has no labels: the value is above zero on no day of the window", [], ~w(200.00 5200)}
    ]

    for {row, closes, fees, paid_in, basis, ticks, amounts} <- table do
      world = base_world(name: "Synthetic Base Portfolio")
      security = create_security!(name: "Synthetic Base Fund")
      put_quotes!(security, closes)
      buy!(world, security, quantity: "50", price: "100", fees: fees, date: start)
      if paid_in, do: deposit!(world, paid_in, paid)

      scope = view_over!([world.depot], [world.cash])
      view = open(masked_conn(), section!(%{"level" => "total", "mode" => "value"}, scope.id))
      figure = view |> element(@section) |> render()

      assert {row, text(view, @section) =~ "In privacy mode the axis " <> basis} == {row, true}
      assert {row, texts(view, @section <> " [data-role='plot-value']")} == {row, ticks}
      assert {row, leaked(figure, amounts)} == {row, []}
    end
  end

  # User story (P2):
  # As the operator reading Cash flow's income bars in the privacy mode,
  # I want the bars to keep their heights and lose their amounts,
  # so that the years still compare while no amount is shown.
  #
  # Acceptance criteria:
  # - A bar's native tooltip keeps its year and its series and names no
  #   amount; the amount under a bar is the placeholder.
  test "Cash flow's bars keep their heights and name no amount", %{paid: paid} do
    {:ok, view, _html} = masked_conn() |> live("/cashflow")
    html = render_async(view)

    titles =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("svg title")
      |> Enum.map(&String.trim(LazyHTML.text(&1)))

    assert "#{paid.year} · Dividends" in titles, inspect(titles)
    refute Enum.any?(titles, &String.ends_with?(&1, ":")), inspect(titles)
    refute Enum.any?(titles, &(&1 =~ ~r/\d+\.\d{2}/)), inspect(titles)
    refute html =~ "123.45"
  end
end
