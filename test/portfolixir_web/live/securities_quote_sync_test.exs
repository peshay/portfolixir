defmodule PortfolixirWeb.SecuritiesQuoteSyncTest do
  # "Sync prices" above the securities list and in a row's menu: the busy
  # button and what the page says of the end. What a sync fetches, stores and
  # skips, and that one runs at a time, is catalog/quote_sync_test.exs. No
  # network: the provider is a function of the test; every name is synthetic.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.WorldFixtures, only: [put_quote!: 3]
  import PortfolixirWeb.PageHelpers, only: [document: 1, node!: 2, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Clock
  alias Portfolixir.LibSource
  alias Portfolixir.SingleFlight
  alias Portfolixir.SourceValues

  # A failed sync is logged; what the log says is catalog/quote_sync_test.exs.
  @moduletag :capture_log

  defmodule Provider do
    @moduledoc false
    # Answers what the test told it to. The page syncs in a task of its own,
    # so the answer stands in the application's environment.
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :told

    @impl true
    def fetch(security, _opts), do: Application.fetch_env!(:portfolixir, __MODULE__).(security)
  end

  setup do
    config = Application.get_env(:portfolixir, QuoteSync, [])

    on_exit(fn ->
      Application.put_env(:portfolixir, QuoteSync, config)
      Application.delete_env(:portfolixir, Provider)
    end)

    %{security: security!("Meridian Global Equity ETF")}
  end

  defp security!(name, attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(
          %{
            name: name,
            currency_code: "EUR",
            asset_class: "etf",
            provider: "portfolio_performance"
          },
          attrs
        )
      )

    security
  end

  # Who answers for the securities: a function, a shipped adapter, or nobody.
  defp provider!(nil), do: adapters!(%{})

  defp provider!(answer) when is_function(answer, 1) do
    Application.put_env(:portfolixir, Provider, answer)
    adapters!(%{"portfolio_performance" => Provider})
  end

  defp provider!(adapter), do: adapters!(%{"portfolio_performance" => adapter})

  defp adapters!(adapters),
    do: Application.put_env(:portfolixir, QuoteSync, enabled?: false, adapter_for: adapters)

  # "Sync prices" above the list, or in the row menu of one security.
  defp sync(view, :list), do: view |> element("#sync-prices") |> render_click()

  defp sync(view, security),
    do: render_click(view, "row_action", %{"action" => "sync", "id" => "#{security.id}"})

  # What the page says once the button is free again, without the note's "×".
  defp answer(view) do
    wait_until(fn -> has_element?(view, "#sync-prices:not([disabled])") end)

    view
    |> node!("#securities-action-result .data-note__body")
    |> Floki.filter_out("button")
    |> text(sep: "")
  end

  # User story (#941):
  # As the operator who pressed "Sync prices",
  # I want the button busy until the sync ends and an answer that counts what
  # was synced, skipped and failed, even where a provider crashes or the
  # sync's own task is killed,
  # so that I can try again without a reload and never read a security
  # nobody fetched as one with fresh prices.
  test "however a sync ends, the button is free again and the answer says what came of it",
       %{conn: conn, security: security} do
    killed = fn _security -> Process.exit(self(), :kill) end

    for {ending, what, provider, answer} <- [
          {"the provider answers", :list, fn _security -> {:ok, []} end, "Prices synced."},
          {"nobody to ask", :list, nil, "Price sync finished: 0 synced, 1 skipped, 0 failed."},
          {"the provider crashes", :list, fn _security -> raise "no such page" end,
           "Price sync finished: 0 synced, 0 skipped, 1 failed."},
          {"the task is killed", :list, killed,
           "Price sync finished: 0 synced, 0 skipped, 1 failed."},
          {"the task of one security is killed", security, killed, "Price sync failed: exited"}
        ] do
      provider!(provider)
      view = open(conn, "/securities")

      assert view |> sync(what) |> document() |> Floki.find("#sync-prices.is-busy[disabled]") !=
               [],
             "#{ending}: the button is not busy"

      assert answer(view) == answer, ending
    end
  end

  # User story (#1033, #1410, the review line on #1411; board
  # ux-design-2026-10-02/07-phone-390, H7.4):
  # As the operator who synced one security,
  # I want a sync that fetched or stored nothing to say why in my language,
  # so that no reason reaches me as the code's term or as a value the
  # provider sent.
  #
  # Acceptance criteria:
  # - Every reason QuoteSync skips one security for has a row here, with its
  #   sentence.
  test "a sync of one security that stores nothing says why in words",
       %{conn: conn, security: security} do
    by_hand = security!("Halvorsen Shipping ASA", %{feed: "MANUAL"})
    running = security!("Larkspur Holding AG")
    closes = fn _security -> {:ok, [%{date: Clock.today(), close: "101.00"}]} end

    test = self()

    start_supervised!(
      {Task,
       fn ->
         SingleFlight.run({:quote_sync, running.id}, fn ->
           send(test, :sync_runs)
           Process.sleep(:infinity)
         end)
       end}
    )

    assert_receive :sync_runs

    rows = [
      {security, nil,
       "Kurssync übersprungen: Für dieses Wertpapier gibt es keinen Kursanbieter."},
      {by_hand, closes,
       "Kurssync übersprungen: Für dieses Wertpapier gibt es keinen Kursanbieter."},
      # The shipped adapter asks for the ticker before it asks its host.
      {security, Yahoo,
       "Kurssync übersprungen: Der Kursanbieter braucht den Ticker des Wertpapiers."},
      {security, fn _security -> {:error, :missing_currency} end,
       "Kurssync übersprungen: Das Wertpapier hat keine Währung."},
      {running, closes,
       "Kurssync übersprungen: Eine Kursaktualisierung dieses Wertpapiers läuft bereits."},
      {security, fn _security -> {:error, {:currency_mismatch, "GBp"}} end,
       "Kurssync fehlgeschlagen: Der Kursanbieter meldet Kurse in GBp, nicht in der Währung des Wertpapiers; nichts wurde gespeichert."},
      {security, fn _security -> {:error, {:invalid_currency, "<b>XX</b>"}} end,
       "Kurssync fehlgeschlagen: Der Kursanbieter hat keine gültige Währung genannt; nichts wurde gespeichert."}
    ]

    reasons =
      for {security, provider, answer} <- rows do
        provider!(provider)
        view = conn |> german() |> open("/securities")
        sync(view, security)
        assert answer(view) == answer
        QuoteSync.sync_security(security).reason
      end

    # Only the full run leaves a retired security out.
    assert skip_reasons() -- reasons == [:retired]

    assert Enum.map([security, by_hand, running], &Quotes.latest(&1.id)) == [nil, nil, nil]
  end

  # Every reason the source of QuoteSync skips a security for: what it hands to
  # `result(security, :skipped, reason)`. A reason a clause takes from a closed
  # list (`when reason in @list`) stands for each of that list; one the reading
  # does not follow stands as it is written, and has no row.
  defp skip_reasons do
    tree = "lib/portfolixir/catalog/quote_sync.ex" |> File.read!() |> LibSource.parse!()

    for {_name, _head, body} = function <- LibSource.defs(tree),
        {:result, _, [_security, :skipped, reason | _]} <- LibSource.nodes(body),
        {value, _function} <- SourceValues.of(reason, function, tree),
        reason <- listed(value, function, tree),
        reason != nil,
        uniq: true,
        do: reason
  end

  defp listed({name, _, context} = variable, {_, _, body} = function, tree)
       when is_atom(context) do
    lists =
      for {:in, _, [{^name, _, _}, list]} <- LibSource.nodes(body),
          {reasons, _function} <- SourceValues.of(list, function, tree),
          do: reasons

    if lists == [], do: [Macro.to_string(variable)], else: Enum.concat(lists)
  end

  defp listed(reason, _function, _tree), do: [reason]

  # User story (security review 2026-10-12, H39; board 07 of
  # ux-design-2026-10-27):
  # As the operator whose providers limit how often they are asked, with a
  # second window open,
  # I want the server to run one sync of the list at a time, whatever a
  # button shows, and the refused window to say so,
  # so that no provider is asked twice for the same prices.
  test "while a sync of the list runs, neither its page nor another starts a second",
       %{conn: conn, security: security} do
    other_security = security!("Halvorsen Shipping ASA")
    test = self()

    # Tells the test of every fetch and waits for its word.
    provider!(fn security ->
      send(test, {:fetch, security.id, self()})

      receive do
        :go -> {:ok, []}
      after
        5_000 -> {:ok, []}
      end
    end)

    page = open(conn, "/securities")
    other_page = open(conn, "/securities")

    sync(page, :list)
    assert_receive {:fetch, first, task}
    send(task, :go)
    assert_receive {:fetch, second, task}

    # The button is off; a client can push its event all the same, and that of
    # the row the sync has done with.
    render_click(page, "sync_now")
    sync(page, %{id: first})
    refute_receive {:fetch, _, _}, 50, "the page that syncs asked the provider again"

    refute has_element?(page, "#securities-action-result .data-note"),
           "the page that syncs started a second sync and was refused"

    sync(other_page, :list)

    assert answer(other_page) ==
             "A price sync of every security is already running; it was not started a second time."

    refute_received {:fetch, _, _}, "the other page asked the provider"

    send(task, :go)
    assert answer(page) == "Prices synced."
    refute_received {:fetch, _, _}, "a refused sync ran after the first"
    assert Enum.sort([first, second]) == Enum.sort([security.id, other_security.id])
  end

  # User story (#1012; board ux-design-2026-10-02/07-phone-390, H7.1b):
  # As the operator who set closes by hand,
  # I want the sync's answer to count the manual quotes that stayed where the
  # provider has a close for the same day, and only those,
  # so that I know why a day did not change instead of reading "Kurse
  # aktualisiert." and wondering.
  test "the answer counts the manual quotes that stayed in the provider's way",
       %{conn: conn, security: security} do
    [long_ago, first, second, third] =
      Enum.map([-1100, -6, -5, -4], &Date.add(Clock.today(), &1))

    for date <- [long_ago, second, third], do: put_quote!(security, date, "104.00")

    provider!(fn _security ->
      {:ok, Enum.map([first, second, third], &%{date: &1, close: "101.00"})}
    end)

    view = conn |> german() |> open("/securities")

    for {released, answer, by_hand, from_provider} <- [
          {[],
           "Kurse aktualisiert. 2 manuelle Kurse blieben stehen, wo der Anbieter einen Schlusskurs lieferte.",
           [long_ago, second, third], [first]},
          {[second],
           "Kurse aktualisiert. Ein manueller Kurs blieb stehen, wo der Anbieter einen Schlusskurs lieferte.",
           [long_ago, third], [first, second]},
          {[third], "Kurse aktualisiert.", [long_ago], [first, second, third]}
        ] do
      for date <- released,
          do: {:ok, _} = Quotes.release_manual(Actor.owner_ui(), security.id, date, date)

      sync(view, :list)
      assert answer(view) == answer

      assert security.id
             |> Quotes.range(long_ago, Clock.today())
             |> Enum.group_by(& &1.source, & &1.date) ==
               %{"manual" => by_hand, "portfolio_performance" => from_provider},
             answer
    end
  end
end
