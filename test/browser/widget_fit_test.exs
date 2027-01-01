defmodule PortfolixirWeb.Browser.WidgetFitTest do
  # A widget's figures and bars where a screen had them wrong, in a real
  # browser: the allocation ring's amount, the drift bars' tracks, the dates
  # under the cycle's picture, a small tile's footer and the add panel's sizes
  # (`widget_fit.js`, which says what each question measures). The rounded
  # amount's own forms: test/portfolixir_web/format_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.CycleFixtures, only: [chain_coin!: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk,
    only: [assert_answers: 2, hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Chains.Registry
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Knowledge.Events

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("widget_fit.js", __DIR__)

  # Invented names and figures: a total of eight digits, categories of five to
  # eight, one far over its target and one a little under, so the drift's
  # figures are of different lengths.
  @holdings [
    {"Shares", "68000", "137.31", "0.3"},
    {"Funds", "41000", "21.07", "0.12"},
    {"Bonds", "9000", "61.3", "0.02"},
    {"Metals", "1200", "48.9", "0.005"}
  ]

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()

    %{
      found:
        run!(@script, %{
          base_url: base_url,
          path: world!(),
          locales: locales(),
          roots: Enum.map(@holdings, &elem(&1, 0))
        })
    }
  end

  defp world! do
    world = base_world()
    today = Clock.today()
    deposit!(world, "18000000", Date.add(today, -40))
    tree = tree!("Steering")

    targets =
      for {name, quantity, price, target} <- @holdings do
        category = category!(tree, name)
        security = create_security!(name: "Synthetic #{name} Holding", ticker: nil)
        buy!(world, security, quantity: quantity, price: price, date: Date.add(today, -30))
        put_quote!(security, today, price)
        assign!(security, category)
        {category, security, target}
      end

    put_targets!(world, for({category, _security, target} <- targets, do: {category, target}))

    # One date due, so „Fällig“ draws its basis in the footer, not a count.
    {_category, due, _target} = hd(targets)
    event!(due, "earnings", Date.add(today, 9), %{confirmed: true})
    four_year_coin!(today)

    small = for widget <- Widgets.kinds(), "S" in widget.sizes, do: widget.key

    tiles =
      for {kind, n} <- Enum.with_index(small),
          do: item(kind, "S", rem(n, 4) * 3 + 1, div(n, 4) * 2 + 1)

    below = div(length(small) + 3, 4) * 2 + 1

    dashboard =
      dashboard!(
        "Fit",
        tiles ++
          [
            item("allocation_drift", "L", 1, below),
            item("bitcoin_cycle", "L", 7, below),
            item("bitcoin_cycle", "XL", 1, below + 4),
            item("allocation", "row", 1, below + 8)
          ]
      )

    "/dashboards/#{dashboard.id}"
  end

  # A coin whose halvings lie four years apart, as Bitcoin's do, the last one
  # 986 days ago: the next halving then stands at about two thirds of the
  # picture, where the last month's date came over it.
  defp four_year_coin!(today) do
    coin = chain_coin!(:litecoin)
    last = Date.add(today, -986)
    interval = Registry.halving_interval(:litecoin)

    windows = [
      {1, -3, {370, 780}, {"10", "900", "150"}},
      {2, -2, {525, 890}, {"500", "15000", "2800"}},
      {3, -1, {546, 925}, {"7500", "56000", "14000"}},
      {4, 0, {530, 905}, {"55000", "115000", "48000"}},
      {5, 1, nil, nil}
    ]

    for {n, windows_on, days, closes} <- windows do
      halving = Date.add(last, windows_on * 1456)
      event!(coin, "halving", halving, %{confirmed: days != nil, chain_height: n * interval})

      if days do
        {top, low} = days
        {start, high, bottom} = closes

        {:ok, _count} =
          Quotes.upsert_many(
            coin.id,
            for {after_halving, close} <- [{0, start}, {top, high}, {low, bottom}] do
              %{
                date: Date.add(halving, after_halving),
                close: Decimal.new(close),
                source: "manual"
              }
            end
          )
      end
    end

    put_quote!(coin, today, "61000")
  end

  defp event!(security, kind, date, attrs) do
    {:ok, event} =
      Events.create_event(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            kind: kind,
            date: date,
            timing: "exact",
            source_quality: "unverified"
          },
          attrs
        )
      )

    event
  end

  # User story:
  # As the operator with a foldable phone, a tablet and a desk,
  # I want a widget's figures to stand clear of each other and of their
  # picture, and bars that compare to be drawn to one length,
  # so that I read them at a glance, whatever I hold.
  #
  # Acceptance criteria:
  # - The amount in the allocation ring, the total's and a category's, stays
  #   inside the ring's hole at every width and in both fonts.
  # - Every drift bar of „Allokation und Drift“ starts at one place and is as
  #   long as the others.
  # - No two dates under „Bitcoin-Zyklus“'s picture stand over each other.
  # - A small tile's footer stands whole inside its tile.
  # - Every size in the add panel stands inside the panel.
  # - The walk names each of these when it is broken on purpose.
  for {question, what} <- [
        ring: "the amount in the allocation ring stays inside its hole",
        bars: "the drift bars are drawn to one length from one place",
        dates: "the dates under the cycle's picture keep clear of each other",
        feet: "a small tile's footer stands whole inside its tile",
        chips: "the add panel's sizes stand inside the panel"
      ] do
    test what, %{found: found} do
      assert_answers(found, unquote(Atom.to_string(question)))
    end
  end

  test "the walk names each rule broken on purpose", %{found: found} do
    assert found["attack"] == []
  end
end
