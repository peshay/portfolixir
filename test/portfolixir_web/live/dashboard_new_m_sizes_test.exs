defmodule PortfolixirWeb.DashboardNewMSizesTest do
  # The four new M's (ADR-0062's amendment of 2026-12-03, points 1 and 6;
  # Sprint 34 C1): „Datenqualität“, „Fällig“, „Abseits des Ziels“ and
  # „Tops und Flops“ take M. Until C3 draws their own M, an M draws what
  # the kind's wide form draws; this test holds that each renders at M on
  # the review seed (priv/demo/finding_surfaces_seed.exs) without a crash,
  # with its head and its footer. Synthetic data only.
  #
  # async: false, group: :dashboards -- the review seed and the stored
  # dashboards share the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO
  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards

  @seed "priv/demo/finding_surfaces_seed.exs"
  @kinds ~w(data_quality due off_target movers)

  setup do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end

    :ok
  end

  # User story (the amendment of 2026-12-03, point 1):
  # As the operator who sizes „Datenqualität“, „Fällig“, „Abseits des
  # Ziels“ or „Tops und Flops“,
  # I want each to take M on a stored dashboard,
  # so that the list their desk S drew has a size of its own.
  #
  # Acceptance criteria:
  # - A dashboard holding the four at M is stored (the layout check takes
  #   M for them).
  # - Each renders at M in German with every read landed: its section
  #   `widget--m` with `data-size="M"`, its title in the head, and the
  #   page raised nothing; „Datenqualität“, „Abseits des Ziels“ and „Tops
  #   und Flops“ draw their footer's link, „Fällig“, which has none (no
  #   screen lists the dates), its basis line, on the tile's line track
  #   (`data-slot="line"`), and its list in the body's
  #   (`data-slot="body"`), so the basis stands above the list, not over
  #   it.
  test "the four kinds render at M", %{conn: conn} do
    layout =
      @kinds
      |> Enum.with_index()
      |> Enum.map(fn {kind, i} ->
        %{"kind" => kind, "size" => "M", "col" => 1 + rem(i, 2) * 6, "row" => 1 + div(i, 2) * 2}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Mittel", "layout" => layout})

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    render_async(view)
    doc = view |> render() |> Floki.parse_document!()

    for {kind, title, part} <- [
          {"data_quality", "Datenqualität", ".widget__foot a"},
          {"due", "Fällig", "[data-role='upcoming-basis'][data-slot='line']"},
          {"off_target", "Abseits des Ziels", ".widget__foot a"},
          {"movers", "Tops und Flops", ".widget__foot a"}
        ] do
      [section] = Floki.find(doc, "section[data-widget-kind='#{kind}'][data-size='M']")
      assert hd(Floki.attribute(section, "class")) =~ "widget--m", kind
      assert section |> Floki.find(".widget__head h2") |> Floki.text() =~ title, kind
      assert Floki.find(section, part) != [], kind
    end

    assert Floki.find(
             doc,
             "section[data-widget-kind='due'] [data-form='wide'][data-slot='body'] ul"
           ) != []
  end
end
