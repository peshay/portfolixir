defmodule PortfolixirWeb.Browser.DashboardCashflowTest do
  # The cash-flow sections of a dashboard in a real browser: what LiveViewTest
  # cannot see, because it applies no stylesheet. The file boots the endpoint
  # once and opens the template „Cash flow“ in Chromium through
  # `dashboard_cashflow.js`; each case reads its own findings. What the
  # sections say is dashboard_cashflow_widgets_test's.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [template_copy!: 1]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      book!: 3,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("dashboard_cashflow.js", __DIR__)

  # One word, as a name pasted without its spaces is.
  @long "Beispielelektrizitaetsversorgungsgesellschaftsbeteiligung"

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 120_000)
    world!()
    dashboard = template_copy!("cashflow")

    args = %{
      base_url: serve!(),
      locales: locales(),
      path: "/dashboards/#{dashboard.id}",
      sections: length(dashboard.layout)
    }

    %{found: run!(@script, args)}
  end

  # User story (#1611; the closing act's design critic):
  # As the operator with fifteen years of bookings, on a laptop, a tablet or a
  # phone,
  # I want every figure of the cash-flow sections inside its section, whatever
  # a security is called,
  # so that one long name does not push the results of all the others out of
  # view.
  #
  # Acceptance criteria (at 1200, 834 and 393 px, in Inter and in the fallback
  # font, in German):
  # - With a security whose name is one word of 57 letters no word and no figure
  #   of a section ends right of the section's text: the word breaks, and a
  #   closed trade's ends in an ellipsis.
  # - Nor with a year of each section open.
  # - Nor with the amounts hidden, whose bars stand for figures of any length.
  test "a long name breaks and the figures stay in view", %{found: found} do
    assert found["figures"] == []
  end

  # User story (#1611):
  # As the same operator,
  # I want the years under a plot to read as years,
  # so that I see which one a bar is.
  #
  # Acceptance criteria:
  # - Two names under a plot stand 4 px apart at least, beside values of seven
  #   digits too.
  # - Each stands under its year's bar, and under its month's in an open year.
  test "the years under a plot stand apart", %{found: found} do
    assert found["years"] == []
  end

  # User story (#1611):
  # As the same operator with more than ten trades,
  # I want „Alle … anzeigen“ to stand apart from the table it opens,
  # so that it does not read as its last row.
  #
  # Acceptance criteria:
  # - At least 12 px stand between a list cut at ten rows and its button.
  test "the button that shows every row stands apart from the table", %{found: found} do
    assert found["more"] == []
  end

  # User story (Sprint 46 G4; ADR-0062's third amendment of 2027-01-01,
  # point 4):
  # As the same operator,
  # I want the years without cents and the year I open to the cent,
  # so that I compare years at a glance and still find a booking's amount.
  #
  # Acceptance criteria:
  # - An open year and its months are drawn to the cent at every width; only a
  #   table that holds a million stays whole on a phone, whose column its cents
  #   do not fit.
  # - Every other year is drawn without cents.
  test "an opened year is drawn to the cent", %{found: found} do
    assert found["cents"] == []
  end

  # User story (UX-DR27, #984, #1620; Sprint 46 G1, ADR-0062's third
  # amendment of 2027-01-01, point 3; board 03 ③):
  # As the same operator reading my closed trades,
  # I want each gain beside the name of its trade, in its sign's colour,
  # so that I read the gains down one edge at every width.
  #
  # Acceptance criteria:
  # - At 1200 and 834 px the trades are a table of five figures each, on a phone
  #   a name and its gain; no figure breaks over two lines, and the gains end on
  #   one edge, each right of its name, however long that is.
  # - A gain, a loss and the dash of a yearly return nobody can state have
  #   their colours.
  test "a closed trade's gain stands beside its name in its colour", %{found: found} do
    assert found["trades"] == []
  end

  defp world! do
    world = base_world()
    lost = create_security!(name: "Saltmarsh Logistics SE")
    buy!(world, lost, quantity: "900", price: "100", date: ~D[2024-01-10])
    sell!(world, lost, quantity: "900", price: "87.50", date: ~D[2026-06-20])
    named = create_security!(name: @long <> " SE")
    short = create_security!(name: "Kestrel NV")
    bench = create_security!(name: "Synthetic Index")
    {:ok, _flagged} = Catalog.update_security(Actor.owner_ui(), bench, %{is_benchmark: true})

    for security <- [short, bench] do
      put_quotes!(security, for(year <- 2012..2026, month <- 1..12, do: close(year, month)))
    end

    for year <- 2012..2026 do
      deposit!(world, "1234567.89", Date.new!(year, 1, 4))

      for security <- [named, short] do
        buy!(world, security,
          date: Date.new!(year, 2, 5),
          quantity: "900",
          price: "100",
          fees: "9"
        )

        sell!(world, security,
          date: Date.new!(year, 11, 6),
          quantity: "900",
          price: "212.50",
          taxes: "2345.67"
        )

        book!(world, "dividend",
          date: Date.new!(year, 5, 15),
          cash_account_id: world.cash.id,
          securities_account_id: world.depot.id,
          security_id: security.id,
          gross_amount: "12345.67",
          taxes: "3086.42"
        )
      end

      if rem(year, 3) == 0 do
        book!(world, "removal",
          date: Date.new!(year, 6, 9),
          cash_account_id: world.cash.id,
          gross_amount: "1050000.5"
        )
      end
    end
  end

  defp close(year, month), do: {Date.new!(year, month, 6), "#{100 + rem(year * month, 37)}.5"}
end
