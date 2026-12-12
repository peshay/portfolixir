defmodule PortfolixirWeb.WealthPositionsScopeTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Fx
  alias PortfolixirWeb.Format

  @auth {"authorization", "Bearer test-api-token"}

  # Two portfolios, the second with base USD (#1124's review seed in small):
  # the first holds Alpha Works in its EUR depot, the second Bravo Freight in
  # its USD depot. One bucket tags the second depot, and the view "Overseas"
  # includes that bucket only, so it holds Bravo Freight and nothing else.
  setup do
    Classifications.ensure_builtins()

    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")

    overseas =
      base_world(
        name: "Overseas",
        currency: "USD",
        cash_name: "Overseas Cash",
        depot_name: "Overseas Depot"
      )

    alpha = create_security!(name: "Alpha Works", ticker: "ALPW")
    bravo = create_security!(name: "Bravo Freight", ticker: "BRVF", currency: "USD")

    buy!(home, alpha, quantity: "10", price: "100", date: ~D[2026-01-05])
    buy!(overseas, bravo, quantity: "4", price: "50", date: ~D[2026-01-05], currency: "USD")
    put_quote!(alpha, ~D[2026-01-06], "110")
    put_quote!(bravo, ~D[2026-01-06], "55")

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Overseas tag"})
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), overseas.depot, [bucket.id])

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Overseas view", include_all: false})

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])

    %{alpha: alpha, bravo: bravo, view: view}
  end

  defp position?(lv, security) do
    has_element?(
      lv,
      ~s(#holdings-positions-table [data-role="holdings-position"][data-security-id="#{security.id}"])
    )
  end

  # User story (#1124; Sprint 20 plan D-8; ADR-0024):
  # As a local portfolio maintainer with a second portfolio,
  # I want Wealth's positions table to read the scope the rest of the page
  # reads,
  # so that a holding the page's notes and totals count is a row I can find,
  # and the table and the notes never disagree on one page.
  #
  # Acceptance criteria:
  # - Under Everything the table lists every portfolio's holdings, the second
  #   portfolio's included.
  # - Under a view it lists the positions the view holds, and no others.
  # - The anatomy does not change: the page's scope line names the scope, and
  #   the table keeps its heading and basis line.
  test "under Everything the positions table lists every portfolio's holdings",
       %{conn: conn, alpha: alpha, bravo: bravo} do
    conn = get(conn, "/portfolio?view=total")
    {:ok, lv, _html} = live(conn, "/portfolio?view=total")
    render_async(lv)

    assert position?(lv, alpha)
    assert position?(lv, bravo)
  end

  test "under a view the positions table lists the positions the view holds",
       %{conn: conn, alpha: alpha, bravo: bravo, view: view} do
    conn = get(conn, "/portfolio?view=#{view.id}")
    {:ok, lv, _html} = live(conn, "/portfolio?view=#{view.id}")
    html = render_async(lv)

    assert html =~ "Scoped to view: Overseas view"
    assert position?(lv, bravo)
    refute position?(lv, alpha)

    assert lv |> element(~s([data-role="positions-basis"])) |> render() =~
             "One row per depot and security, valued at the newer of the latest " <>
               "stored close and the last own booked price."
  end

  # User story (#1124; the page's view-gone fallback):
  # As a local portfolio maintainer whose view was deleted in another tab,
  # I want the positions table to follow the page when it falls back to
  # Everything,
  # so that the rows match the scope the notice says the page now shows.
  #
  # Acceptance criteria:
  # - After the page degrades to Everything, the table lists every
  #   portfolio's holdings again.
  test "when the view is deleted the table follows the page back to Everything",
       %{conn: conn, alpha: alpha, bravo: bravo, view: view} do
    conn = get(conn, "/portfolio?view=#{view.id}")
    {:ok, lv, _html} = live(conn, "/portfolio?view=#{view.id}")
    render_async(lv)
    refute position?(lv, alpha)

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    # The period switch reloads the scoped performance under the stale id,
    # which degrades the page to Everything.
    lv |> element(~s(button[phx-value-period="ytd"])) |> render_click()
    html = render_async(lv)

    assert html =~ "The selected view no longer exists"
    assert position?(lv, alpha)
    assert position?(lv, bravo)
  end

  # The API's answer for Everything over the same period: the total, the
  # securities and the cash of `GET /api/v1/valuation` (today's, so no
  # period), and the TTWROR of `GET /api/v1/performance?period=max`.
  defp api_everything(conn) do
    valuation = api_data(conn, "/api/v1/valuation")
    performance = api_data(conn, "/api/v1/performance?period=max")

    %{
      total: Format.money(Decimal.new(valuation["total_with_cash"])),
      securities: Format.money(Decimal.new(valuation["total_value"])),
      cash: Format.money(Decimal.new(valuation["total_cash"])),
      ttwror: Format.signed_percent(Decimal.new(performance["ttwror"])) <> "%"
    }
  end

  defp api_data(conn, path) do
    build_conn()
    |> Map.put(:host, conn.host)
    |> put_req_header("accept", "application/json")
    |> put_req_header(elem(@auth, 0), elem(@auth, 1))
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(lv, selector) do
    lv
    |> element(selector)
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp notices(lv) do
    lv |> render() |> Floki.parse_document!() |> Floki.find(~s([data-role="view-gone-notice"]))
  end

  # A stored rate, so the USD depot counts in the EUR totals of both scopes.
  defp store_usd_rate do
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-01-05],
          rate: "1.25",
          source: "manual"
        }
      ])
  end

  # User story (S40 G1, #1530, R-026):
  # As a local portfolio maintainer whose view was deleted in a second
  # session,
  # I want „Vermögen“ to fall back to Everything for every figure at once,
  # so that no total, summary or position is left over from a view that no
  # longer exists beside figures of another scope.
  #
  # Acceptance criteria:
  # - After the deletion and a period switch on Holdings, the header's
  #   total, securities and cash, the TTWROR and the positions are
  #   Everything's, each equal to the API's answer for Everything over the
  #   same period.
  # - The notice that the view no longer exists shows once.
  test "a deleted view leaves no figure behind on Holdings",
       %{conn: conn, alpha: alpha, bravo: bravo, view: view} do
    store_usd_rate()

    conn = get(conn, "/portfolio?view=#{view.id}")
    {:ok, lv, _html} = live(conn, "/portfolio?view=#{view.id}")
    render_async(lv)

    # The view's total: Bravo's 4 × 55 USD at 1.25, its depot alone.
    assert text(lv, "#count-kpi-total [data-count-digits]") == "176.00"

    # The second session deletes the view while this page still holds it.
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    lv |> element(~s(button[phx-value-period="max"])) |> render_click()
    render_async(lv)
    render_async(lv)

    # Everything: 1,100.00 + 176.00 in the depots, -1,000.00 - 160.00 in
    # the cash accounts the buys drew on.
    expected = api_everything(conn)
    assert expected.total == "116.00"

    assert text(lv, "#count-kpi-total [data-count-digits]") == expected.total
    assert text(lv, "#count-kpi-securities [data-count-digits]") == expected.securities
    assert text(lv, ~s([data-role="cash-amount"] b)) == expected.cash
    assert text(lv, "#kpi-ttwror strong") == expected.ttwror
    assert position?(lv, alpha)
    assert position?(lv, bravo)
    assert length(notices(lv)) == 1
  end

  # User story (S40 G1, #1530, R-026):
  # As a local portfolio maintainer on „Allokation & Ziele“ whose view was
  # deleted in a second session,
  # I want the tab's summary line to fall back to Everything with the rest,
  # so that its total and TTWROR are never the deleted view's.
  #
  # Acceptance criteria:
  # - After the deletion and a period switch on the address, the summary
  #   line's total and TTWROR are Everything's, each equal to the API's
  #   answer for Everything over the same period.
  # - The notice that the view no longer exists shows once.
  test "a deleted view leaves no figure behind on the allocation tab",
       %{conn: conn, view: view} do
    store_usd_rate()

    conn = get(conn, "/portfolio?tab=allocation&view=#{view.id}")
    {:ok, lv, _html} = live(conn, "/portfolio?tab=allocation&view=#{view.id}")
    render_async(lv)

    assert text(lv, ~s([data-role="kpi-summary"])) =~ "Total incl. cash 176.00 EUR"

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    render_patch(lv, "/portfolio?tab=allocation&view=#{view.id}&period=max")
    render_async(lv)
    render_async(lv)

    expected = api_everything(conn)
    assert expected.total == "116.00"
    summary = text(lv, ~s([data-role="kpi-summary"]))

    assert summary =~ "Total incl. cash #{expected.total} EUR"
    assert summary =~ "TTWROR Max #{expected.ttwror}"
    assert length(notices(lv)) == 1
  end

  defp allocation_text(lv), do: text(lv, "#portfolio-allocation")

  defp eventually(fun, tries \\ 50) do
    cond do
      fun.() -> true
      tries == 0 -> false
      true -> Process.sleep(50) && eventually(fun, tries - 1)
    end
  end

  # User story (S40 closing act, G1's surface; #1530, R-026):
  # As a local portfolio maintainer on „Allokation & Ziele“ whose view was
  # deleted in a second session while a tree switch was still reading,
  # I want the allocation to stay Everything's once the page fell back,
  # so that a late answer under the deleted view never replaces it.
  #
  # Acceptance criteria:
  # - An allocation read started under the view that answers after the
  #   page degraded to Everything changes nothing: the allocation still
  #   lists Everything's positions, Alpha Works among them.
  test "a late allocation answer under the deleted view leaves Everything's in place",
       %{conn: conn, view: view} do
    store_usd_rate()

    path = "/portfolio?tab=allocation&alloc=positions&view=#{view.id}"
    conn = get(conn, path)
    {:ok, lv, _html} = live(conn, path)
    render_async(lv)
    refute allocation_text(lv) =~ "Alpha Works"

    # A tree switch starts the allocation read under the view; its task is
    # held before it answers (the view still exists when its worker reads).
    current = :sys.get_state(lv.pid).socket.assigns.classification_id

    other =
      Classifications.list_classifications()
      |> Enum.map(& &1.id)
      |> Enum.find(&(&1 != current))

    tree_path = "#{path}&classification=#{other}"
    render_patch(lv, tree_path)
    {_ref, task, :start} = :sys.get_state(lv.pid).socket.private.live_async[:allocation]
    :erlang.suspend_process(task)
    # The worker answers the held task with the view's allocation.
    Process.sleep(300)

    # The second session deletes the view; a period switch degrades the page.
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)
    render_patch(lv, "#{tree_path}&period=max")
    # `render_async/1` would wait for the held task too.
    assert eventually(fn -> allocation_text(lv) =~ "Alpha Works" end)
    everything = allocation_text(lv)
    assert everything =~ "Alpha Works"

    # The held read answers now, under the deleted view.
    :erlang.resume_process(task)
    render_async(lv)

    assert allocation_text(lv) == everything
    assert length(notices(lv)) == 1
  end
end
