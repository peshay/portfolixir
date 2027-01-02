defmodule PortfolixirWeb.Browser.WidgetPreviewTest do
  # A widget looked at before it is added, and the bar at the foot of the edit
  # mode (ADR-0062's third amendment of 2027-01-01, points 4 and 5; board
  # ux-design-2027-01-01-sprint46/02; Sprint 46 V8), in a real browser: the
  # preview is fitted by a client script and opened, walked and left by another,
  # so LiveViewTest sees neither. The file boots the endpoint once on a free
  # loopback port, seeds a synthetic world and drives Chromium once through
  # `widget_preview.js`, which says what each question measures. What the dialog
  # stores, and that the preview stores nothing, is
  # test/portfolixir_web/live/widget_add_dialog_test.exs and
  # dashboard_preview_test.exs.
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

  import Portfolixir.CycleFixtures, only: [recent_shift: 2, synthetic_cycle_coin!: 1]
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
      put_quotes!: 2,
      put_targets!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk,
    only: [
      assert_answers: 2,
      hold_sandbox!: 2,
      keep_derived!: 0,
      locales: 0,
      run!: 2,
      serve!: 0
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets

  @moduletag :browser
  # What the walk may take, its connection's owner and the test longer: the walk
  # gives itself up first, and says how far it came. It takes three quarters of
  # a minute on the four cores CI has.
  @walk_ms 240_000
  @moduletag timeout: 300_000

  @script Path.expand("widget_preview.js", __DIR__)

  # A kind the dashboard holds already: looked at, it stands on the page twice.
  @held "performance"

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    path = world!()
    keep_derived!()

    kinds =
      for kind <- Widgets.kinds() do
        sizes =
          for size <- kind.sizes, size != "full" do
            {:ok, {columns, _rows}} = Widgets.dimensions(size)
            %{size: size, columns: columns}
          end

        %{key: kind.key, sizes: sizes}
      end

    args = %{
      base_url: base_url,
      locales: locales(),
      edited: path,
      held: @held,
      kinds: kinds,
      opens: Map.new(Widgets.kinds(), &{&1.key, &1.default_size}),
      time_ms: @walk_ms
    }

    %{found: run!(@script, args), args: args, looks: 3 * length(Enum.flat_map(kinds, & &1.sizes))}
  end

  # Invented names and figures: three funds in a tree with targets, one sold in
  # part, so that most kinds have something to draw and the rest say what is
  # missing.
  defp world! do
    world = base_world()
    today = Clock.today()
    deposit!(world, "40000", Date.add(today, -400))
    tree = tree!("Steering")

    targets =
      for {name, quantity, price, target} <- [
            {"Shares", "120", "100", "0.5"},
            {"Bonds", "80", "60", "0.3"},
            {"Metals", "30", "150", "0.1"}
          ] do
        category = category!(tree, name)
        security = create_security!(name: "Synthetic #{name} Fund", ticker: nil)
        buy!(world, security, quantity: quantity, price: price, date: Date.add(today, -390))

        put_quotes!(
          security,
          for {days, factor} <- [{390, "1"}, {200, "1.2"}, {90, "0.9"}, {30, "1.1"}, {0, "1.15"}] do
            close = price |> Decimal.new() |> Decimal.mult(Decimal.new(factor))
            {Date.add(today, -days), Decimal.to_string(close, :normal)}
          end
        )

        assign!(security, category)
        {category, security, target}
      end

    put_targets!(world, for({category, _security, target} <- targets, do: {category, target}))
    {_category, sold, _target} = hd(targets)
    sell!(world, sold, quantity: "20", price: "115", date: Date.add(today, -60))
    # The coin of „Bitcoin-Zyklus“, whose plot writes names beside what it draws;
    # not held, so the other kinds do not change.
    synthetic_cycle_coin!(
      shift_days: recent_shift(today, 300),
      closes_after: [{~D[2020-10-01], "350"}, {~D[2021-01-15], "250"}, {~D[2021-01-25], "320"}]
    )

    dashboard =
      dashboard!("Looked at", [
        item(@held, "L", 1, 1),
        item("total_value", "S", 7, 1),
        item("allocation_drift", "L", 1, 5)
      ])

    "/dashboards/#{dashboard.id}"
  end

  # User story (ADR-0062's third amendment of 2027-01-01, points 4 and 5):
  # As the operator arranging a dashboard on a phone, a tablet or at the desk,
  # I want to see a widget with my own figures before I add it, and to add it
  # from wherever I am on the page,
  # so that I do not add three to find the one I want.
  #
  # Acceptance criteria:
  # - Every kind is drawn in every size it has at 382, 951 and 1440 px, inside
  #   its stage, as wide as the strip of twelve fields says, without an error
  #   in the browser's console.
  # - From „Bearbeiten“ to two widgets on the dashboard without leaving the
  #   dialog, by touch and by keyboard, at each width; the focus stays in the
  #   dialog, and Escape puts it back on the button.
  # - „Alle Widgets“ shows the same look and asks which dashboard it is for.
  # - The bar at the foot ends where the navigation or the window does, and
  #   covers neither the last widget nor the control that holds the focus.
  # - Every control of the dialog has a name, 44 px under a finger and a
  #   contrast of 4.5 or more in both themes; no id stands twice on the page.
  # - The walk names each of these when it is broken on purpose.
  for {question, what} <- [
        looks: "every kind in every size is drawn whole in its stage",
        added: "a widget is looked at and added by finger and by key",
        all: "„Alle Widgets“ shows the same look and asks where it goes",
        foot: "the bar at the foot covers nothing",
        access: "the dialog's names, ids, targets and colours"
      ] do
    test what, %{found: found} do
      assert_answers(found, unquote(Atom.to_string(question)))
    end
  end

  test "no look was left out, and each rule broken on purpose is named", %{
    found: found,
    looks: looks
  } do
    assert found["rows"]["looks"] == looks
    assert found["attack"] == []
  end

  # Acceptance criteria:
  # - A walk that runs out of time ends there, and says that it did and how many
  #   of the looks it had done; it does not wait in vain at each that is left.
  test "a walk whose time is up says so", %{args: args, looks: looks} do
    given_up =
      assert_raise ExUnit.AssertionError, fn -> run!(@script, %{args | time_ms: 1}) end

    assert given_up.message =~ "the walk was given up after 0 s: its time is up"
    assert given_up.message =~ "It came to: looks 0 of #{looks}, added 0"
  end
end
