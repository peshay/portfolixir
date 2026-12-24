defmodule Portfolixir.Net.ProviderParseBoundsTest do
  # Provider bodies are parsed in time linear in their size, and every parse
  # runs under a wall-clock guard of its own. Synthetic bodies only, Req plug
  # stubs only: no network. A call still running at the budget is killed, so
  # a regression fails in seconds rather than hanging the suite.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.Assertions, only: [wait_until: 1]
  import Portfolixir.LogoFixtures, only: [stub_logo_lookup!: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3, send_json: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.LogoLookup.CompaniesLogo
  alias Portfolixir.Catalog.LogoLookup.Wikipedia
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.Fx.RateSync.Ecb
  alias Portfolixir.Net.ParseGuard

  # Above the parse guard's own bound, and far above what a linear parse of
  # the bodies below needs.
  @budget_ms 8_000

  @opener "<Cube time='2020-01-01'>"
  @day "<Cube time='2020-01-02'><Cube currency='USD' rate='1.1'/>" <>
         "<Cube currency='JPY' rate='120.5'/></Cube>\n"

  # -- helpers -----------------------------------------------------------------

  # Runs fun in a task; answers how it ended within the budget. A call still
  # running at the budget is killed and reported as :still_running.
  defp within_budget(fun) do
    started = System.monotonic_time(:millisecond)
    task = Task.async(fun)

    case Task.yield(task, @budget_ms) || Task.shutdown(task, :brutal_kill) do
      {:ok, value} -> {:returned, value, System.monotonic_time(:millisecond) - started}
      {:exit, reason} -> {:exited, reason}
      nil -> :still_running
    end
  end

  defp ms(fun) do
    {us, _} = :timer.tc(fun)
    div(us, 1000)
  end

  defp unclosed_metas, do: String.duplicate("<meta ", div(512 * 1024, 6))

  defp openers_only(bytes), do: String.duplicate(@opener, div(bytes, byte_size(@opener)))

  defp legit_history(bytes),
    do:
      "<gesmes:Envelope><Cube>" <>
        String.duplicate(@day, max(div(bytes, byte_size(@day)), 1)) <> "</Cube></gesmes:Envelope>"

  defp serving(content_type, body), do: recorded(&send_as(&1, content_type, body))

  # -- ECB history ---------------------------------------------------------------

  # User story (security review 2026-10-12, H50):
  # As the operator whose FX history comes from the ECB,
  # I want the history parse to cost time in proportion to the body,
  # so that a hostile or broken feed cannot keep a scheduler busy for hours.
  #
  # Acceptance criteria:
  # - A body of dated openers that never close is answered at once with no
  #   rows; a legit-shaped history of twice the size still parses.
  test "ECB history: a body of unclosed dated openers is answered within the budget" do
    # Control: a legit-shaped history twice the hostile size parses at once.
    legit = legit_history(2 * 1024 * 1024)
    req = serving("text/xml", legit)

    assert {:returned, {:ok, rows}, legit_ms} =
             within_budget(fn -> Ecb.fetch_history(req: req) end)

    assert rows != []
    assert [{"www.ecb.europa.eu", _}] = requests()

    # Scaling evidence, run directly on the public parser.
    small_ms = ms(fn -> Ecb.parse_history(openers_only(32 * 1024)) end)
    double_ms = ms(fn -> Ecb.parse_history(openers_only(64 * 1024)) end)

    hostile = openers_only(1024 * 1024)
    req = serving("text/xml", hostile)
    result = within_budget(fn -> Ecb.fetch_history(req: req) end)

    # The fetch itself completed (the stub served the body); what runs on is
    # the parse, outside Net.Http's deadline.
    assert [{"www.ecb.europa.eu", _}] = requests()

    assert match?({:returned, {:ok, []}, _}, result),
           "Ecb.fetch_history/1 was still parsing a #{byte_size(hostile)}-byte body of unclosed " <>
             "<Cube time=..> openers after #{@budget_ms} ms (killed). A legit-shaped " <>
             "#{byte_size(legit)}-byte history took #{legit_ms} ms through the same path. " <>
             "parse_history/1 on 32 KiB of openers: #{small_ms} ms, on 64 KiB: #{double_ms} ms " <>
             "(a quadratic parse grows x4 per doubling)."
  end

  # User story (security review 2026-10-12, H50):
  # As the operator or the agent asking for an FX backfill,
  # I want a hostile history body to end its run promptly,
  # so that the next backfill is not refused as already in progress.
  #
  # Acceptance criteria:
  # - A run a hostile body was served to ends within the budget.
  # - The next backfill, over a healthy body, is not answered
  #   {:error, :backfill_in_progress} but stores its rates.
  test "ECB history: the FX-backfill single-flight key is free again after a hostile body" do
    hostile = serving("text/xml", openers_only(1024 * 1024))
    healthy = serving("text/xml", legit_history(1))

    {first, _log} =
      with_log(fn -> within_budget(fn -> RateSync.backfill(provider: Ecb, req: hostile) end) end)

    assert [{"www.ecb.europa.eu", _}] = requests()

    assert {:returned, _, _} = first,
           "#{@budget_ms} ms after a hostile ECB history body was served, RateSync.backfill/1 " <>
             "still parses it while it holds :fx_backfill: the next backfill would be " <>
             "answered {:error, :backfill_in_progress} (the API's 409)."

    # The operator's (or the agent's) next backfill: the day's two rates.
    assert {:ok, %{upserted: 2}} = RateSync.backfill(provider: Ecb, req: healthy)
  end

  # -- companieslogo og:image ------------------------------------------------------

  # User story (security review 2026-10-12, H50):
  # As the operator whose logos are discovered in the background,
  # I want the companieslogo page to be searched in time linear in its size,
  # so that a hostile page cannot stall a lookup.
  #
  # Acceptance criteria:
  # - A page of tag starts that never close is answered :not_found at once;
  #   a legit page with its og:image last still yields the image.
  test "companieslogo: a page of unclosed <meta starts is answered within the budget" do
    # Control: a 2 MiB page of ordinary closed meta tags with the og:image last.
    legit =
      "<html><head>" <>
        String.duplicate(~s(<meta name="synthetic" content="value">), 52_000) <>
        ~s(<meta property="og:image" content="https://companieslogo.com/img/synthetic.png">) <>
        "</head></html>"

    req = serving("text/html", legit)

    assert {:returned, {:ok, "https://companieslogo.com/img/synthetic.png"}, legit_ms} =
             within_budget(fn -> CompaniesLogo.fetch_image_url("Synthetic Co", req: req) end)

    assert [{"companieslogo.com", _}] = requests()

    hostile = unclosed_metas()
    req = serving("text/html", hostile)
    result = within_budget(fn -> CompaniesLogo.fetch_image_url("Synthetic Co", req: req) end)

    assert [{"companieslogo.com", _}] = requests()

    assert match?({:returned, :not_found, _}, result),
           "CompaniesLogo.fetch_image_url/2 was still matching og:image over a " <>
             "#{byte_size(hostile)}-byte page of '<meta ' starts after #{@budget_ms} ms (killed). " <>
             "A legit #{byte_size(legit)}-byte page took #{legit_ms} ms."
  end

  # -- Wikipedia search title ------------------------------------------------------

  # User story (security review 2026-10-12, H50):
  # As the operator whose logos are discovered in the background,
  # I want a search candidate's text fields bounded before any pattern runs,
  # so that a hostile title cannot stall a lookup.
  #
  # Acceptance criteria:
  # - A title of unclosed parentheses is answered :not_found at once, and so
  #   is a long balanced title.
  test "Wikipedia search: a candidate title of unclosed parentheses is answered within the budget" do
    answer = fn title ->
      recorded(fn
        %{request_path: "/w/rest.php/v1/search/page"} = conn ->
          send_json(conn, %{
            "pages" => [
              %{"key" => "Synthetic_Hostile", "title" => title, "description" => "company"}
            ]
          })

        conn ->
          Plug.Conn.send_resp(conn, 404, "")
      end)
    end

    # Control: a 1 MiB title with balanced parentheses.
    legit_title = String.duplicate("Synthetic Hostile (holding) ", 37_000)

    req = answer.(legit_title)

    assert {:returned, :not_found, legit_ms} =
             within_budget(fn -> Wikipedia.search_logo("Synthetic Hostile Co", req: req) end)

    hostile_title = String.duplicate("(", 256 * 1024)
    req = answer.(hostile_title)
    result = within_budget(fn -> Wikipedia.search_logo("Synthetic Hostile Co", req: req) end)

    assert match?({:returned, :not_found, _}, result),
           "Wikipedia.search_logo/2 was still tokenizing a #{byte_size(hostile_title)}-byte " <>
             "candidate title of '(' after #{@budget_ms} ms (killed). A " <>
             "#{byte_size(legit_title)}-byte balanced title took #{legit_ms} ms."
  end

  # -- LogoDiscovery GenServer -----------------------------------------------------

  # User story (security review 2026-10-12, H50):
  # As the operator whose logos are discovered in the background,
  # I want the discovery process to stay responsive while it reads a page,
  # so that one hostile page does not stop discovery for every security.
  #
  # Acceptance criteria:
  # - The discovery process answers a state probe within the budget while it
  #   handles a hostile companieslogo page.
  test "LogoDiscovery: the discovery GenServer stays responsive while a hostile logo page is parsed" do
    # Created while discovery is off, so nothing is enqueued to the app's own
    # discovery process.
    create_security!(name: "Synthetic Hostile Co", ticker: nil, asset_class: "equity")
    hostile = unclosed_metas()

    stub_logo_lookup!(
      recorded(fn
        %{host: "companieslogo.com"} = conn -> send_as(conn, "text/html", hostile)
        %{request_path: "/w/rest.php/v1/search/page"} = conn -> send_json(conn, %{"pages" => []})
        conn -> Plug.Conn.send_resp(conn, 404, "")
      end)
    )

    prior_enabled = Application.get_env(:portfolixir, :enable_logo_discovery, false)
    Application.put_env(:portfolixir, :enable_logo_discovery, true)
    on_exit(fn -> Application.put_env(:portfolixir, :enable_logo_discovery, prior_enabled) end)

    # Captured throughout: a fixed version may log a bounded lookup failure
    # from the GenServer while the probe waits.
    {{probe, info}, _log} =
      with_log(fn ->
        pid = start_supervised!({LogoDiscovery, name: :provider_parse_discovery})
        # The GenServer reached the companieslogo page for this security.
        wait_until(fn -> List.keymember?(requests(), "companieslogo.com", 0) end)

        probe =
          try do
            {:answered, :sys.get_state(pid, @budget_ms)}
          catch
            :exit, {:timeout, _} -> :timeout
          end

        info = Process.info(pid, [:current_stacktrace, :message_queue_len])
        stop_supervised!(:provider_parse_discovery)
        {probe, info}
      end)

    frames = info && Enum.take(info[:current_stacktrace] || [], 4)

    assert match?({:answered, _}, probe),
           "The LogoDiscovery GenServer did not answer a :sys.get_state/2 probe within " <>
             "#{@budget_ms} ms while handling a hostile companieslogo page. Its stack: " <>
             inspect(frames)
  end

  # -- shapes, without a clock -----------------------------------------------------

  # User story (security review 2026-10-12, H50):
  # As the operator whose FX history comes from the ECB,
  # I want each dated block read on its own,
  # so that an opener that never closes costs nothing and hides no day.
  #
  # Acceptance criteria:
  # - The published days around stray unclosed openers parse as before.
  # - A body of openers only yields no rows.
  test "ECB history: dated blocks parse on their own, stray openers yield nothing" do
    days = legit_history(4_000)
    expected = Ecb.parse_history(days)
    assert expected != []

    assert Ecb.parse_history(@opener <> days <> String.duplicate(@opener, 64)) == expected
    assert Ecb.parse_history(openers_only(64 * 1024)) == []
  end

  # User story (security review 2026-10-12, H50):
  # As the operator,
  # I want every provider parse to run under the HTTP client's kind of
  # wall-clock guard,
  # so that a parse that runs long or fails does so alone, with a named error,
  # and never takes down the caller that asked for it.
  #
  # Acceptance criteria:
  # - A parse that returns answers {:ok, value}; one that throws, raises or
  #   exits answers {:error, {:parse_failed, _}}; one past its bound answers
  #   {:error, :parse_timeout}. The caller lives on.
  # - A parse past its bound leaves no process behind.
  test "a provider parse runs under a wall-clock guard of its own" do
    test_pid = self()

    runs_on = fn ->
      send(test_pid, {:parser, self()})
      Process.sleep(:infinity)
    end

    for {parse, fun, bound, answer} <- [
          {"returns", fn -> :parsed end, 5_000, {:ok, :parsed}},
          {"throws", fn -> throw(:hostile) end, 5_000,
           {:error, {:parse_failed, {:throw, :hostile}}}},
          {"raises", fn -> raise "hostile" end, 5_000, {:error, {:parse_failed, RuntimeError}}},
          {"exits", fn -> exit(:hostile) end, 5_000,
           {:error, {:parse_failed, {:exit, :hostile}}}},
          {"runs on", runs_on, 50, {:error, :parse_timeout}}
        ] do
      assert {parse, ParseGuard.run(fun, bound)} == {parse, answer}
    end

    assert_received {:parser, parser}
    refute Process.alive?(parser)
  end
end
