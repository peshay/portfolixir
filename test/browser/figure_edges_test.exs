defmodule PortfolixirWeb.Browser.FigureEdgesTest do
  # How every widget draws its figures, in every size it takes (DESIGN.md,
  # "Figures: one set of rules"; ADR-0062's third amendment of 2027-01-01):
  # measured through `figure_edges.js`, which says what each rule asks, on
  # dashboards that together hold every kind, filled by the review seed
  # (priv/demo/finding_surfaces_seed.exs). The components the widgets draw
  # with: figure_parts_test.exs.
  #
  # What does not keep the rules yet stands in `figure_edges_open.txt`. A
  # change that puts a kind right writes `-` for its sizes there; a kind that
  # keeps the rules and still stands there fails, so the file only shrinks.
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
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, keep_derived!: 0, run!: 2, serve!: 0]

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("figure_edges.js", __DIR__)
  @open Path.expand("figure_edges_open.txt", __DIR__)

  # Three windows, in each two fonts as the page loads and opened and once with
  # longer figures, the folding phone's two under a finger, loaded and opened, the
  # wider one without its menu too, and two fonts in English.
  @looks 3 * (2 * 2 + 1) + 2 * 2 * 2 + 2 + 2

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    ids = Enum.map(every_kind!(), & &1.id)
    beside = beside!().id
    keep_derived!()
    %{found: run!(@script, %{base_url: base_url, ids: ids, beside: beside})}
  end

  # User story (Sprint 46 F5; the amendment's points 2 and 3; plan D-1):
  # As the operator who reads any widget in any size,
  # I want the figures of a group at one right edge, each in a place of its
  # own, and nothing cut or beside its tile,
  # so that I compare them by running down an edge instead of reading a
  # sentence.
  #
  # Acceptance criteria:
  # - Every registered kind in every size it takes, at windows of 382 px, of
  #   951 px beside the unfolded menu and of 1200 px, in Inter and in DejaVu
  #   Sans, as it loads and with its entries and disclosures open, at 382 and
  #   951 px under a finger too, there also without the menu, and in English at
  #   951 px: the rules `edges`, `level`, `names`, `rows`, `height`, `running`,
  #   `outside`, `minus` and `drawn` of the script.
  # - Every kind's L beside an M with a figure, a line and companions, whose
  #   lines on the grid are its own too, at 1200 and 1470 px: the rule `rows`.
  # - A kind and size that breaks one stands in `figure_edges_open.txt`; one
  #   that breaks none does not.
  test "a widget's figures end at one edge, in a place of their own", %{found: found} do
    assert found["seen"] == Map.new(tiles(), fn {kind, size} -> {"#{kind} #{size}", @looks} end)
    for {rule, asked} <- found["asked"], do: assert(asked > 0, "„#{rule}“ asked nothing")

    broken = Enum.group_by(found["findings"], &hd/1, &tl/1)
    open = for {kind, sizes} <- open(), size <- sizes, do: "#{kind} #{size}"

    assert Map.drop(broken, open) == %{}, report(Map.drop(broken, open))

    kept = open -- Map.keys(broken)

    assert kept == [], """
    These keep the rules now: #{Enum.join(kept, ", ")}. Take the size off its line
    in #{Path.relative_to_cwd(@open)}, and write `-` where none is left.
    """
  end

  # A line per registered kind, in the alphabet's order, an empty line between
  # two of them: lanes that each change their own kinds' lines do not meet.
  test "the open kinds stand one a line, by name" do
    assert Enum.map(open(), &elem(&1, 0)) == Widgets.kinds() |> Enum.map(& &1.key) |> Enum.sort()
    assert for({kind, sizes} <- open(), size <- sizes, do: {kind, size}) -- tiles() == []

    lines = @open |> File.read!() |> String.split("\n", trim: false)

    assert [] ==
             for(
               [a, b] <- Enum.chunk_every(lines, 2, 1, :discard),
               a =~ ~r/^\w+:/,
               b != "",
               do: b
             )
  end

  # User story (the story workflow's "a walk attacks itself"):
  # As the maintainer who trusts this walk,
  # I want each rule broken on a page and named, and what is there but not
  # drawn left alone,
  # so that a silent walk means widgets in order.
  test "each broken rule is named", %{found: found} do
    assert found["attacks"] == []
    assert [] == for({attack, 0} <- found["tried"], do: attack)
  end

  defp report(broken) do
    for {tile, findings} <- Enum.sort(broken), into: "\n" do
      lines =
        findings
        |> Enum.uniq_by(fn [rule, _where, what] -> {rule, what |> String.split(":") |> hd()} end)
        |> Enum.take(6)
        |> Enum.map_join("\n", fn [rule, where, what] -> "    #{rule}, #{where}: #{what}" end)

      "#{tile} (#{length(findings)} findings)\n#{lines}\n"
    end
  end

  defp open do
    for line <- File.stream!(@open), line = String.trim(line), line != "", line =~ ~r/^[^#]/ do
      [kind, sizes] = String.split(line, ": ")
      {kind, if(sizes == "-", do: [], else: String.split(sizes))}
    end
  end

  # Every registered kind in every size it takes on a dashboard: the grid's
  # and „Zeile“.
  defp tiles do
    for kind <- Widgets.kinds(), size <- kind.sizes, size != "full", do: {kind.key, size}
  end

  # Five dashboards, each opened in a window of its own at the same time.
  defp every_kind! do
    tiles()
    |> Enum.chunk_every(ceil(length(tiles()) / 5))
    |> Enum.with_index(1)
    |> Enum.map(fn {items, n} ->
      {layout, _row} =
        Enum.map_reduce(items, 1, fn {kind, size}, row ->
          {item(kind, size, 1, row), row + height(size)}
        end)

      dashboard!("Kanten #{n}", layout)
    end)
  end

  # Every kind's L, each beside an M that fills the grid's lines.
  defp beside! do
    large = for {kind, "L"} <- tiles(), do: kind

    layout =
      for {kind, n} <- Enum.with_index(large),
          item <- [item(kind, "L", 1, 4 * n + 1), item("total_value", "M", 7, 4 * n + 1)],
          do: item

    dashboard!("Kanten nebeneinander", layout)
  end

  defp height(size) do
    case Widgets.dimensions(size) do
      {:ok, {_width, height}} -> height
      :error -> 1
    end
  end
end
