defmodule Portfolixir.Catalog.LogoDiscoveryTest do
  # The background queue that looks for missing logos. A case reads its result
  # once the queue is empty, so what was left alone was really passed over.
  # Sets the application's environment and drains its one queue: not async.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.LogoFixtures, only: [png: 0, stub_logo_lookup!: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3, send_json: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Journal

  setup do
    prior = Application.get_env(:portfolixir, :enable_logo_discovery, false)
    on_exit(fn -> Application.put_env(:portfolixir, :enable_logo_discovery, prior) end)
    %{dir: stub_logo_lookup!(recorded(&answer/1))}
  end

  # User story:
  # As a local portfolio maintainer importing many securities at once,
  # I want Portfolixir to look for the missing logos in the background, of
  # the rows the missing-logo list shows,
  # so that companies and funds get logos without row-by-row clicks, and
  # nothing else is looked up behind my back.
  #
  # Acceptance criteria:
  # - Each company and fund without a logo is looked up and its image stored,
  #   journaled as the logo system job's write.
  # - No request goes out for a government bond, whose fallback is the flag,
  #   for a retired security, a benchmark, or one whose logo I removed.
  test "the scan fetches the missing logos of companies and funds, and of nothing else",
       %{dir: dir} do
    company = create!("Arbolia Inc.")
    fund = create!("iShares Core Examplia World UCITS ETF")
    create!("Anleihe USA 21/47", %{isin: "USEXMPL21490"})
    create!("Brindle Inc.", %{is_retired: true})
    create!("Corvala Inc.", %{is_benchmark: true})
    {:ok, _} = Catalog.remove_logo(Actor.owner_ui(), create!("Delmara Inc."), storage_dir: dir)

    enable!()
    assert :ok = LogoDiscovery.enqueue_missing_security_logos()
    await_empty_queue()

    assert Enum.sort(requests()) == [
             {"en.wikipedia.org", "/api/rest_v1/page/summary/Arbolia%20Inc."},
             {"en.wikipedia.org", "/api/rest_v1/page/summary/iShares"},
             {"example.test", "/logo.png"},
             {"example.test", "/logo.png"}
           ]

    assert stored_logos() == %{
             "Arbolia Inc." => "/security_logos/#{company.id}.png",
             "iShares Core Examplia World UCITS ETF" => "/security_logos/#{fund.id}.png"
           }

    assert Enum.sort(File.ls!(dir)) == Enum.sort(["#{company.id}.png", "#{fund.id}.png"])

    for security <- [company, fund] do
      assert [entry] =
               Journal.list_entries(
                 resource_type: "security",
                 operation: :update,
                 resource_id: to_string(security.id)
               )

      assert {entry.actor_type, entry.actor_label, entry.after["attributes"]["logo_source"]} ==
               {:system_job, "logo", "wikipedia"}
    end
  end

  # User story:
  # As a local portfolio maintainer creating a security,
  # I want logo lookup to start by itself after the record is stored,
  # so that I don't have to ask for the logo row by row.
  #
  # Acceptance criteria:
  # - With logo discovery on, `create_security/2` queues the security's
  #   lookup; with it off, no request goes out.
  test "a new security's logo is looked up at once, where discovery is on", %{dir: dir} do
    create!("Quiet Inc.")
    await_empty_queue()
    assert requests() == []

    enable!()
    security = create!("Automatic Logo Inc.")
    await_empty_queue()

    assert stored_logos() == %{"Automatic Logo Inc." => "/security_logos/#{security.id}.png"}
    assert File.read!(Path.join(dir, "#{security.id}.png")) == png()
  end

  # User story:
  # As a local portfolio maintainer with securities imported before logo
  # discovery was reliable,
  # I want the background process to pick up missing logos after the app starts,
  # so that I do not need a manual bulk action just to backfill old rows.
  #
  # Acceptance criteria:
  # - Startup of the logo queue scans existing logo-less candidates, where
  #   logo discovery is on.
  test "the queue scans for missing logos when it starts, where discovery is on" do
    security = create!("Torvane, Inc.")

    off = {:global, {__MODULE__, :off, self()}}
    start_supervised!({LogoDiscovery, name: off})
    await_empty_queue(off)
    assert requests() == []

    enable!()
    on = {:global, {__MODULE__, :on, self()}}
    start_supervised!({LogoDiscovery, name: on})
    await_empty_queue(on)
    assert stored_logos() == %{"Torvane, Inc." => "/security_logos/#{security.id}.png"}
  end

  # User story (#933, review pass 1):
  # As an operator whose discovered logo files were lost with the volume,
  # I want the boot reconciliation to hand the marked rows to discovery,
  # so that discovered logos come back by themselves at once, not at the next
  # periodic rescan, while a manual logo whose file is gone is never replaced
  # behind my back and waits for my upload.
  #
  # Acceptance criteria:
  # - The reconciliation's work (Catalog.reconcile_logos/0, what the boot task
  #   runs) marks both rows and queues the missing-logo scan itself; the test
  #   queues nothing.
  # - The marked unlocked row gets its logo back: a file in the directory and
  #   the mark cleared.
  # - The marked locked manual row keeps its path, source, lock and mark, and
  #   no file is written for it.
  test "a marked discovered logo is fetched again through the reconciliation; a manual one is not",
       %{dir: dir} do
    prior_store = Application.get_env(:portfolixir, LogoStore, [])
    Application.put_env(:portfolixir, LogoStore, Keyword.put(prior_store, :storage_dir, dir))
    on_exit(fn -> Application.put_env(:portfolixir, LogoStore, prior_store) end)

    lost! = fn name, attrs ->
      security = create!(name)
      path = "/security_logos/#{security.id}.png"
      {:ok, security} = Catalog.put_logo_attributes(security, Map.put(attrs, "logo_path", path))
      security
    end

    discovered = lost!.("Arbolia Inc.", %{"logo_source" => "wikipedia"})
    manual = lost!.("Brindle Inc.", %{"logo_source" => "manual", "logo_locked" => true})

    enable!()
    assert {:ok, %{marked: 2}} = Catalog.reconcile_logos()
    await_empty_queue()

    assert File.ls!(dir) == ["#{discovered.id}.png"]

    status = &Catalog.logo_status(Catalog.get_security!(&1.id))
    assert %{has_logo: true, file_missing: false} = status.(discovered)

    assert status.(manual) == %{
             path: "/security_logos/#{manual.id}.png",
             source: "manual",
             has_logo: false,
             locked: true,
             file_missing: true
           }
  end

  # User story (security review 2026-10-12, H39):
  # As the operator whose logo sources limit how often they are asked,
  # I want "Retry logo lookup for all" to queue every missing logo, and to do
  # nothing while a lookup is still due,
  # so that a retry never reads the catalog and queues it again halfway.
  test "a retry queues the missing logos, but not while a lookup is due" do
    prior = Application.fetch_env!(:portfolixir, :logo_discovery_drain_ms)
    on_exit(fn -> Application.put_env(:portfolixir, :logo_discovery_drain_ms, prior) end)
    # No lookup comes due within the test.
    Application.put_env(:portfolixir, :logo_discovery_drain_ms, :timer.hours(1))

    name = {:global, {__MODULE__, :retry, self()}}
    queue = start_supervised!({LogoDiscovery, name: name})
    queued = fn -> :queue.to_list(:sys.get_state(queue).queue) end

    # A security queues its own lookup while the discovery is on.
    first = create!("Kestrel Point Inc.")
    enable!()
    LogoDiscovery.retry_missing_security_logos(name)
    assert queued.() == [first.id]

    enable!(false)
    create!("Halvorsen Shipping Inc.")
    enable!()
    LogoDiscovery.retry_missing_security_logos(name)
    assert queued.() == [first.id]
  end

  # As an import leaves a security: no asset class stored.
  defp create!(name, attrs \\ %{}) do
    imported = %{
      name: name,
      currency_code: "USD",
      provider: "portfolio_performance",
      feed: "PORTFOLIO_PERFORMANCE"
    }

    {:ok, security} = Catalog.create_security(Actor.owner_ui(), Map.merge(imported, attrs))
    security
  end

  defp enable!(on? \\ true),
    do: Application.put_env(:portfolixir, :enable_logo_discovery, on?)

  # The server answers between two lookups, never during one: with nothing
  # queued and nothing due, every security asked for before has had its turn.
  defp await_empty_queue(server \\ LogoDiscovery) do
    wait_until(fn ->
      state = :sys.get_state(server)
      :queue.is_empty(state.queue) and not state.scheduled?
    end)
  end

  defp stored_logos do
    for security <- Catalog.list_securities(),
        path = security.attributes["logo_path"],
        into: %{},
        do: {security.name, path}
  end

  # Every title has a page, and every page the same image.
  defp answer(%{request_path: "/api/rest_v1/page/summary/" <> _title} = conn),
    do: send_json(conn, %{originalimage: %{source: "https://example.test/logo.png"}})

  defp answer(%{request_path: "/logo.png"} = conn), do: send_as(conn, "image/png", png())
  defp answer(conn), do: Plug.Conn.send_resp(conn, 404, "not found")
end
