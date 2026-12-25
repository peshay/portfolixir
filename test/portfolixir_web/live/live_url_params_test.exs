defmodule PortfolixirWeb.LiveUrlParamsTest do
  @moduledoc false
  # group: :dashboards -- the setup stores a dashboard, whose create takes
  # the advisory lock that counts them (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards
  @moduletag :sweep

  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers, only: [open: 2, settle: 1, text: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, create_security!: 0, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Portfolios.Snapshots
  alias PortfolixirWeb.LiveSource

  @past_bigint "99999999999999999999999"
  @past_int4 "2147483648"

  # What stands behind a key: a number past each range, a word, a list, a map.
  @malformed ["=" <> @past_bigint, "=" <> @past_int4, "=not-a-number", "[]=1", "[a]=1"]

  # Keys a page may be handed that its own source does not read: the view
  # scope (a plug), the changed-since cut, the id shapes the range guard
  # knows, and those a module beside the page reads (the benchmark's choice,
  # the tax scope, the crash section).
  @shared_keys ~w(view since id security_id classification_id
                  benchmark benchmark_order benchmark_rate holder year
                  crash crash_list crash_universe)

  # A key a page does not look at while another stands beside it, so it is
  # opened alone too: a range names the period before a year does, and a year
  # before a token does.
  @hidden_keys %{"/portfolio" => ~w(year period)}

  # Every page of the live session, from the router, so a page added later is
  # swept without anyone remembering to.
  @live_pages PortfolixirWeb.Router
              |> Phoenix.Router.routes()
              |> Enum.filter(&(&1.plug == Phoenix.LiveView.Plug))
              |> Enum.map(fn route ->
                {module, _action, _opts, _extra} = route.metadata.phoenix_live_view
                {route.path, module}
              end)

  setup do
    world = base_world()
    security = create_security!()
    buy!(world, security)
    put_quote!(security, ~D[2026-01-02], "100")

    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Tree"})

    {:ok, _snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-01-02]})

    {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})

    %{security: security, tree: tree, dashboard: dashboard}
  end

  # User story (#868, E25 S4 F16):
  # As the operator following a link whose parameters were mangled,
  # I want the page to open with what it can read and drop the rest,
  # so that a bad URL never answers a server error.
  #
  # Acceptance criteria:
  # - On every live route, every parameter the page reads (and the shared
  #   keys), set past the bigint range or past the int4 range, renders or
  #   redirects — never a 500 on the static render and never a crash on the
  #   connected one.
  # - The same holds for a non-numeric value, a list and a map in every key.
  # - A year no calendar holds and a snapshot id no row can carry open the
  #   page on its default.
  #
  # One address carries every key with the same bad value; only an address
  # that fails is opened again key by key, to name the key.
  for {path, module} <- @live_pages do
    @tag page: {path, module}
    test "#{path}: every parameter it reads survives an out-of-range or malformed value",
         %{conn: conn, page: {path, module}} = context do
      base = page_url(path, context)
      keys = Enum.uniq(LiveSource.param_keys(module) ++ @shared_keys)

      crashes =
        for malformed <- @malformed,
            together <- [keys | Enum.map(Map.get(@hidden_keys, path, []), &[&1])],
            url = url(base, together, malformed),
            reason = visit(conn, url),
            reason != :ok,
            crash <- keys_that_crash(conn, base, together, malformed) || [{url, reason}],
            do: crash

      assert crashes == [],
             "#{inspect(module)} crashed on:\n" <>
               Enum.map_join(crashes, "\n", fn {url, reason} -> "  #{url}: #{reason}" end)
    end
  end

  test "an out-of-range snapshot or tax year opens the page on its default", %{conn: conn} do
    {:ok, _newest} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Newest", as_of: ~D[2026-01-03]})

    compared = "[data-role='snapshot-comparison'] h2"
    year = "[data-role='tax-years'] [aria-current='true']"
    last_year = Integer.to_string(Date.utc_today().year - 1)

    for {address, selector, shown} <- [
          {"/snapshots?snapshot=#{@past_bigint}", compared, "Comparison against “Newest”"},
          {"/tax?year=#{@past_bigint}", year, last_year},
          {"/tax?year=#{@past_int4}", year, last_year}
        ] do
      assert {address, conn |> open(address) |> text(selector, sep: "")} == {address, shown}
    end
  end

  defp page_url("/securities/:id", %{security: security}), do: "/securities/#{security.id}"
  defp page_url("/classifications/:id", %{tree: tree}), do: "/classifications/#{tree.id}"
  defp page_url("/dashboards/:id", %{dashboard: board}), do: "/dashboards/#{board.id}"
  defp page_url(path, _context), do: path

  defp url(base, keys, malformed), do: base <> "?" <> Enum.map_join(keys, "&", &(&1 <> malformed))

  # The addresses of one key that fail, or nil where only several together do.
  defp keys_that_crash(conn, base, keys, malformed) do
    crashes =
      for key <- keys,
          url = url(base, [key], malformed),
          reason = visit(conn, url),
          reason != :ok,
          do: {url, reason}

    if crashes != [], do: crashes
  end

  # `:ok` when the page renders, after a redirect or two, else why it did
  # not: an exception on the static render, an exit on the connected mount.
  defp visit(conn, url, redirects \\ 2) do
    case live(conn, url) do
      {:ok, view, _html} ->
        # The page's own async reads run on what the URL selected, too.
        settle(view)
        :ok

      {:error, {kind, %{to: to}}} when kind in [:redirect, :live_redirect] and redirects > 0 ->
        visit(conn, to, redirects - 1)

      {:error, {_kind, %{to: to}}} ->
        "still redirects, to #{to}"
    end
  rescue
    exception -> Exception.format_banner(:error, exception)
  catch
    :exit, {{exception, _stack}, _} when is_exception(exception) ->
      Exception.format_banner(:error, exception)

    :exit, reason ->
      inspect(reason)
  end
end
