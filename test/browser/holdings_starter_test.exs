defmodule PortfolixirWeb.Browser.HoldingsStarterTest do
  # The starter „Bestände“ against Wealth's tab „Bestände“ in a real
  # browser (Sprint 32 W1; I57; ADR-0062's amendment of 2026-11-25, point
  # 5; board ux-design-2026-11-25-sprint32/02 ①), through
  # `holdings_starter.js` with Playwright, on the review seed
  # (priv/demo/finding_surfaces_seed.exs), the starters stored as the boot
  # stores them (`Portfolixir.Dashboards.Starters.seed/0`).
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("holdings_starter.js", __DIR__)
  @sections ~w(wealth_key_figures data_notes performance contribution positions cash_accounts)

  setup %{sandbox_owner: owner} do
    hold_sandbox!(owner, 900_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    %{base_url: base_url, dashboard: holdings_starter!()}
  end

  # User story (board 02 ①):
  # As the operator who opens the starter „Bestände“,
  # I want it to show Wealth's tab „Bestände“ section by section,
  # so that the dashboard I can change looks like the tab I know.
  #
  # Acceptance criteria:
  # - On the review seed at 1200 px, the starter's widgets are, in reading
  #   order, the tab's sections in the tab's order, each a „Zeile“:
  #   Kennzahlen, Datenhinweise, Performance, Beitrag je Position,
  #   Positionen, Verrechnungskonten.
  # - Each widget draws its section's figure as the tab does: the total,
  #   the data notes, the period's badge, the contribution's sum, the
  #   position rows, the cash accounts.
  # - The check's attack: two sections swapped, or a figure not the tab's,
  #   is named.
  test "the starter „Bestände“ draws the tab's sections, in order, as the tab does", %{
    base_url: base_url,
    dashboard: dashboard
  } do
    result = run!(@script, %{base_url: base_url, id: dashboard.id})
    assert result["ok"] == true, result["error"] || inspect(result)

    starter = result["starter"]
    wealth = result["wealth"]
    assert problems(starter, wealth) == []

    # The check's own attack: the same answer with two sections swapped,
    # or one figure that differs from the tab's, is named.
    [first, second | rest] = starter
    assert {:order, _} = List.keyfind(problems([second, first | rest], wealth), :order, 0)

    changed = [Map.put(first, "figure", "1,00 EUR") | tl(starter)]
    assert {:figure, "wealth_key_figures"} in problems(changed, wealth)
  end

  # What a starter's answer gets wrong against the tab's: the sections or
  # their order, a size other than „Zeile“, a figure missing or not the
  # tab's.
  defp problems(starter, wealth) do
    order =
      if Enum.map(starter, & &1["kind"]) == @sections and
           Enum.map(wealth, & &1["kind"]) == @sections,
         do: [],
         else: [{:order, {Enum.map(starter, & &1["kind"]), Enum.map(wealth, & &1["kind"])}}]

    sizes = for mine <- starter, mine["size"] != "row", do: {:size, mine["kind"]}

    figures =
      for {mine, tab} <- Enum.zip(starter, wealth),
          mine["kind"] == tab["kind"],
          mine["figure"] in [nil, ""] or figure(mine) != figure(tab),
          do: {:figure, mine["kind"]}

    order ++ sizes ++ figures
  end

  # The total is compared as its amount; Wealth's card carries its
  # currency and its composition beside it.
  defp figure(%{"kind" => "wealth_key_figures", "figure" => text}),
    do: Regex.run(~r/[\d.]+,\d{2}/, text)

  defp figure(%{"figure" => text}), do: text

  # The starters as the boot stores them; „Bestände“ is the copy of the
  # template „holdings“.
  defp holdings_starter! do
    {:ok, %{stored: stored}} = Starters.seed()
    assert "holdings" in stored
    Enum.find(Dashboards.list_dashboards(), &(&1.template_key == "holdings"))
  end
end
