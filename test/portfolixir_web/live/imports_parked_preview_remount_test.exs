defmodule PortfolixirWeb.ImportsParkedPreviewRemountTest do
  # What a browser session's parked preview costs and shows on a later visit
  # of the Imports page. async: false, since the preview store, the heap cap
  # and a call trace belong to the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import Portfolixir.DatabaseProbe, only: [capture_all_queries: 1]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      isin: 2,
      json: 1,
      old_reading: 1,
      parse!: 2,
      purchase: 4
    ]

  import Portfolixir.WorldFixtures, only: [cash!: 2, portfolio!: 1]

  import PortfolixirWeb.ImportsPage,
    only: [confirm: 1, mapping_params: 1, mapping_row: 2, upload: 3]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, settle: 1, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Imports
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Ledger
  alias Portfolixir.LockRace
  alias Portfolixir.LoweredHeapCap
  alias Portfolixir.Portfolios

  # One browser session: 24 characters of base64url, or the CSRF protection
  # puts a token of its own in its place.
  @token "HHHHHHHHHHHHHHHHHHHHHH08"

  # Stored under the reading before ADR-0053, the purchase and the interest
  # differ from what the file books today: the page lists them to correct.
  @export [
    "2024-01-02;Einlage;;;;10.000,00;;;10.000,00;Girokonto;;;",
    "2024-01-15;Kauf;Nordwind Industrie AG;10;150,00;1.500,00;2,50;;1.502,50;Depot;Girokonto;;",
    "2024-06-30;Zinsen;;;;5,75;;1,20;4,55;Tagesgeld;;;"
  ]

  setup %{conn: conn} do
    key = PreviewStore.key_for(@token)
    on_exit(fn -> PreviewStore.delete(key) end)

    %{
      conn: init_test_session(conn, %{"_csrf_token" => @token}),
      key: key,
      portfolio: portfolio!("Import target")
    }
  end

  # User story (security review 2026-10-12, H07 and H58):
  # As the operator of an instance whose UI anyone on the host can reach,
  # I want a plain load of the Imports page to cost the same whatever its
  # browser session has parked,
  # so that repeated loads of a session with a parked preview cannot exhaust
  # the node's memory, nor lock the page for that session.
  #
  # Acceptance criteria:
  # - Under a heap cap that the load of a session with nothing parked fits,
  #   the load of a session fits too that has 20,000 bookings parked, each
  #   with a note long enough to stand outside the heap.
  test "a plain load costs no more heap with a preview parked", %{conn: conn, key: key} do
    note = String.duplicate("n", 100)
    booking = "2024-01-15;Kauf;Synthetic AG;1;10,00;10,00;;;10,00;Depot;Girokonto;#{note};"
    preview = parse!(csv([booking]), "large.csv")
    [entry] = preview.entries
    entries = for row <- 2..20_001, do: %{entry | source_row: row}
    :ok = PreviewStore.put(key, %{preview | entries: entries}, %{})

    nothing_parked =
      init_test_session(build_conn(), %{"_csrf_token" => "HHHHHHHHHHHHHHHHHHHHHH07"})

    # The words of 16 MiB. Each load is the first act of a process of its own,
    # as a request is, and answers the cap it ran under.
    bytes = 16 * 1_048_576
    words = div(bytes, :erlang.system_info(:wordsize))

    {loads, _log} =
      with_log(fn ->
        LoweredHeapCap.run(bytes, fn ->
          for {name, conn} <- [{"nothing parked", nothing_parked}, {"a preview parked", conn}],
              do: {name, load_in_own_process(conn)}
        end)
      end)

    assert loads == [{"nothing parked", {200, words}}, {"a preview parked", {200, words}}]
  end

  defp load_in_own_process(conn) do
    {pid, ref} =
      spawn_monitor(fn ->
        %{status: status} = get(conn, "/imports")
        {:max_heap_size, %{size: cap}} = Process.info(self(), :max_heap_size)
        exit({:shutdown, {status, cap}})
      end)

    receive do
      {:DOWN, ^ref, :process, ^pid, {:shutdown, answer}} -> answer
      {:DOWN, ^ref, :process, ^pid, reason} -> reason
    after
      30_000 -> flunk("GET /imports did not answer")
    end
  end

  # User story (security review 2026-10-12, H08 and H53):
  # As the operator who previewed a large export of mine,
  # I want the Imports page to open again with that preview, by reload and by
  # navigation, showing what the upload computed,
  # so that a preview the page could show once never locks the page, and no
  # visit judges the whole file again.
  #
  # Acceptance criteria:
  # - Once the upload's dry run has answered, a reload of /imports and a live
  #   navigation to it show the preview with its counts, and run neither the
  #   passes over every entry the upload ran nor the dry run.
  test "a later visit shows the parked preview without computing it again", %{conn: conn} do
    count_calls!()
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "export.csv", csv(@export))
    assert Enum.filter(calls(), fn {_pass, calls} -> calls == 0 end) == []
    count_calls!()

    assert conn |> get("/imports") |> html_response(200)
    reloaded = open(conn, "/imports")

    {:ok, other, _html} = live(conn, "/buckets")
    {:ok, navigated, _html} = live_redirect(other, to: "/imports")

    for {visit, view} <- [reload: reloaded, navigation: settle(navigated)] do
      count = text(view, mapping_row("cash", "Girokonto") <> " [data-role='mapping-count']")
      assert {visit, count} == {visit, "2 bookings new"}
    end

    assert Enum.reject(calls(), fn {_pass, calls} -> calls == 0 end) == []
  end

  # The passes over every entry an upload makes, the dry run the last.
  @passes [
    {Imports, :resolve_securities, 1},
    {Imports, :resolve_accounts, 2},
    {Imports, :cash_corrections, 2},
    {Imports, :reimport_counts, 2}
  ]

  # Counts the calls of each pass, in any process, from now on.
  defp count_calls! do
    Code.ensure_loaded!(Imports)
    for pass <- @passes, do: 1 = :erlang.trace_pattern(pass, true, [:call_count])
    on_exit(fn -> for pass <- @passes, do: :erlang.trace_pattern(pass, false, [:call_count]) end)
  end

  defp calls do
    for {_module, function, _arity} = pass <- @passes do
      {:call_count, calls} = :erlang.trace_info(pass, :call_count)
      {function, calls}
    end
  end

  # User story (security review 2026-10-12, H53):
  # As the operator who drops a file on the Imports page, and reopens the
  # page while its preview is parked,
  # I want neither to wait for a lock or write anything before I confirm,
  # so that looking at a file never holds up my agent's writes.
  #
  # Acceptance criteria:
  # - Dropping a file of new accounts, new securities with an ISIN and new
  #   bookings asks for no lock and writes no row, although its dry run
  #   judges all of them; a later visit of the page does neither.
  test "a preview takes no lock and writes nothing before the confirm", %{conn: conn} do
    security = &%{"name" => "Synthetic Fund #{&1}", "isin" => isin("XS", &1), "currency" => "EUR"}
    accounts = {"Synthetic Depot", "Synthetic Cash"}

    rows =
      for n <- 1..3,
          do: purchase(accounts, security.(n), {"1", "100.25"}, "2024-01-1#{n}")

    file = json([deposit("Synthetic Cash", "1000.00", "2024-01-10") | rows])

    {view, on_upload} =
      capture_all_queries(fn ->
        {:ok, view, _html} = live(conn, "/imports")
        upload(view, "synthetic.json", file)
        view
      end)

    # Only the dry run knows it: it ran, and is among the queries.
    moves = mapping_row("cash", "Synthetic Cash") <> " [data-role='mapping-cash']"
    assert text(view, moves) == "Balance moves by +699.25 EUR"

    {_view, on_visit} = capture_all_queries(fn -> open(conn, "/imports") end)

    for {step, queries} <- [upload: on_upload, visit: on_visit] do
      held = for %{query: sql} = query <- queries, writes?(sql) or LockRace.lock?(query), do: sql
      assert {step, held} == {step, []}
    end
  end

  defp writes?(sql), do: sql =~ ~r/\b(INSERT INTO|UPDATE|DELETE FROM)\b/

  # User story (security review 2026-10-12, H08):
  # As the operator who reloads the Imports page with a preview parked,
  # I want it to show what the upload showed,
  # so that a visit never fails on, or hides, something the upload computed
  # and the parked summary left out.
  #
  # Acceptance criteria:
  # - The preview reads the same on the page that uploaded the file, on a
  #   visit that takes over the parked summary and on one that computes it
  #   again, the bookings to correct among it.
  test "a visit shows the preview the upload showed", %{conn: conn, key: key} = world do
    uploaded = upload_correctable!(world)
    summarised = open(conn, "/imports")

    {preview, mapping} = PreviewStore.get(key)
    :ok = PreviewStore.put(key, preview, mapping)
    computed = open(conn, "/imports")

    assert has_element?(uploaded, "#import-correction")
    assert tags(summarised) == tags(uploaded)
    assert tags(computed) == tags(uploaded)
  end

  # The page tag by tag, so that a failure shows the ones that differ.
  defp tags(view),
    do: view |> element("#imports-workspace") |> render() |> String.split(~r/(?=<)/)

  # User story (security review 2026-10-12, H08):
  # As the operator who corrected the bookings a parked preview listed,
  # I want a later visit to show the preview as it is after the correction,
  # so that what the upload computed never brings back what I already did.
  #
  # Acceptance criteria:
  # - After the correction, a visit shows the preview with no booking left to
  #   correct.
  test "a visit after a correction lists nothing left to correct", %{conn: conn} = world do
    view = upload_correctable!(world)
    assert has_element?(view, "#import-correction")

    view |> element("#import-correction-open") |> render_click()
    view |> element("#import-correction-confirm") |> render_click()
    settle(view)
    refute has_element?(view, "#import-correction")

    visit = open(conn, "/imports")
    assert has_element?(visit, "form#pp-import-apply")
    refute has_element?(visit, "#import-correction")
  end

  # The page of an upload whose bookings are stored under the older reading.
  defp upload_correctable!(%{conn: conn, portfolio: portfolio}) do
    file = csv(@export)
    file |> parse!("export.csv") |> old_reading() |> apply!(portfolio)

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "export.csv", file)
    view
  end

  # User story:
  # As a local portfolio maintainer mid-way through mapping an import,
  # I want to switch the language without losing my preview or my mapping,
  # and to go on mapping on the page I opened again,
  # so that I can confirm in my preferred language without uploading the file
  # again, and what the confirm books is what I chose last.
  #
  # Acceptance criteria:
  # - After an upload and a changed mapping, the page opened in German in the
  #   same browser session shows the preview with that mapping.
  # - A cash account changed there is the one the confirm books on; what was
  #   mapped before the change of language holds, and the parked preview is
  #   gone.
  test "the mapping survives a change of language, and is changed there, until the import",
       %{conn: conn, key: key, portfolio: portfolio} do
    reserve = cash!(portfolio, "Reserve")
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, "export.csv", csv(@export))

    # The file settles the depot on "Girokonto".
    settles = "depot[#{Mapping.row_key("depot", "Depot")}][cash]"

    view
    |> form("#pp-import-apply", %{"bucket_tag" => "Kept tag", settles => "pp:Tagesgeld"})
    |> render_change()

    page = open(german(conn), "/imports")
    assert text(page, "#import-books-title") == "Was die Bestätigung bucht"
    assert attribute(page, "input[name='bucket_tag']", "value") == "Kept tag"

    assert attribute(page, "select[name='#{settles}'] option[selected]", "value") ==
             "pp:Tagesgeld"

    onto_reserve = mapping_params(%{"cash" => %{"Girokonto" => "existing:#{reserve.id}"}})
    page |> element("#pp-import-apply") |> render_change(onto_reserve)
    settle(page)
    assert confirm(page) =~ "Import abgeschlossen"

    names = Map.new(Portfolios.list_cash_accounts(), &{&1.id, &1.name})
    booked = Enum.map(Ledger.list_transactions(), &{&1.type, names[&1.cash_account_id]})

    assert Enum.sort(booked) ==
             [{"buy", "Reserve"}, {"deposit", "Reserve"}, {"interest", "Tagesgeld"}]

    [depot] = Portfolios.list_securities_accounts()
    assert names[depot.cash_account_id] == "Tagesgeld"
    refute PreviewStore.parked?(key)
  end
end
