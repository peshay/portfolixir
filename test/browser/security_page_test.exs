defmodule PortfolixirWeb.Browser.SecurityPageTest do
  # The page of a security and the list it stands in, in a real browser:
  # where a row of tabs comes to rest, what the keys and the pointer do,
  # where the focus lands, and how a phone draws the tabs. LiveViewTest
  # applies no CSS and runs no client script, so the file boots the endpoint
  # once and drives Chromium through `security_page.js` with Playwright; each
  # case reads the findings of its own question. What the pages say is the
  # live tests'.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import Portfolixir.NewsFixtures, only: [story!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 4,
      put_quote!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Predictions

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("security_page.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)
    asked = %{base_url: serve!(), filters: DataQuality.ids()}
    %{found: run!(@script, Map.merge(world!(), asked))}
  end

  # User story (#668, #702, #857, #876, #1033; DESIGN.md -> Tab row overflow,
  # D6):
  # As the operator arriving on a tab from a link, a reload or a shared
  # address on a phone,
  # I want the tab I am on whole and in view, in the row over the news and in
  # a security's,
  # so that the row says where I am instead of showing its first tabs.
  #
  # Acceptance criteria (a security's row at 390 px, the news' at 320 px, where
  # it is wider than its window):
  # - On arrival and after the page selected another tab, the current one is
  #   whole, a tab starts at the row's left edge and the row marks the ends
  #   it stands at; the page itself is not scrolled.
  # - Under prefers-reduced-motion the row gets there in one step.
  # - The row's end is a tab's start as well, also after the window became
  #   wider or narrower; a tab chosen there leaves the row where it is.
  # - A row let go between two tabs comes to rest on one.
  # - A row that goes with its page no longer listens to the window's size.
  # - Every tab is 44 px high under a thumb, the news' 34 px under a mouse,
  #   where its row is whole and marks no end as open.
  #   Being the current one makes its tab bold and no wider.
  test "the current tab is in view, and a row of tabs rests on a tab", %{found: found} do
    assert found["tabs"] == %{"rows" => 21, "wrong" => []}
  end

  # User story (#450, UX-DR17):
  # As the operator moving through a security's tabs by keyboard, or waiting
  # for one,
  # I want the arrow keys to walk the row and a tab to say that it is
  # loading,
  # so that I need no pointer, and no click feels dead.
  #
  # Acceptance criteria:
  # - Left and right select the neighbour and wrap at both ends, Home and End
  #   the first and the last; the focus goes with the selection and the page
  #   does not scroll.
  # - From the click until its panel is there, a tab has the progress cursor,
  #   the accent and a ring.
  test "the arrow keys walk the tabs, and a tab says that it is loading", %{found: found} do
    assert found["keys"] == %{"rows" => 2, "wrong" => []}
  end

  # User story (#770, #1163; the review of Sprint 21 PR gamma 2, S2):
  # As the operator pointing at a day of a security's chart,
  # I want its date, its close and my trade as the page writes them,
  # so that the chart reads my language and names a currency once.
  #
  # Acceptance criteria (German, in EUR and in percent):
  # - Under the pointer stand the display strings the server sent, a trade's
  #   line on its day alone, and nothing is added to them.
  # - They go when the pointer leaves the chart.
  test "a day under the pointer reads as the server wrote it", %{found: found} do
    assert found["chart"] == %{"rows" => 4, "wrong" => []}
  end

  # User story (#450, #1010, #1029, #1142):
  # As the operator reading the securities and a security's trades,
  # I want the app dense without the browser's zoom, and a column's sort a
  # head and not a button,
  # so that more records fit the screen and each part looks like what it is.
  #
  # Acceptance criteria:
  # - The page is set in 13 px, a row of the list in 12 px with 7 by 9 px
  #   around it, the top bar is 52 px high, a security's pane keeps 12 px;
  #   nothing is zoomed or scaled.
  # - A head that sorts has no ground, edge or shadow, and shows its arrow.
  # - The note above the closed trades and the line below keep 8 px. What
  #   colour their figures have is table_anatomy_test.exs.
  test "the list and a security's pane are dense and drawn as tables", %{found: found} do
    assert found["list"] == %{"rows" => 6, "wrong" => []}
  end

  # The note of the asset classes outside the set has no gutter, at either
  # width: C-103 of the test review's findings. These two go with its repair.
  @without_gutter [
    "asset_class_outside_set: it stands 0 and 0 px from the panel's edges, not 24",
    "asset_class_outside_set: it stands 0 and 0 px from the panel's edges, not 14"
  ]

  # User story (#561, #1121; board 02, rule 2):
  # As the operator who followed a data-quality count to its list,
  # I want what the list says about it in line with the rest of the page,
  # so that a note reads as part of the list it is about.
  #
  # Acceptance criteria (every data-quality filter, 1200 and 390 px):
  # - Whatever a filter adds to the list, a note or a button, stands between
  #   the chips and the list, 24 px from the panel's edges and 14 px on a
  #   phone; two notes are 8 px apart.
  # - The bonds on two scales, the missing logos and the asset classes
  #   outside the set have such a block.
  test "what a filter says about its list keeps the panel's gutter", %{found: found} do
    assert found["says"] == %{
             "rows" => length(DataQuality.ids()),
             "wrong" => @without_gutter
           }
  end

  # User story (#1029, #1059, #1142; Sprint 26 V1; UX-DR27):
  # As the operator reading a security's trades, position and predictions on
  # a phone,
  # I want every word of them on the screen,
  # so that I scroll down and never sideways.
  #
  # Acceptance criteria (390 px, a touch screen):
  # - A lot and a position without a cost, whose reason only a screen reader
  #   hears, do not widen the page.
  # - "Price & currency return" stands inside its pill, at least 28 px high.
  # - A closed trade is a row with its figures at its end, and no table; an
  #   unmatched sale has its quantity beside its day.
  # - A resolved call's facts stand two abreast, its excess in the colour of
  #   plain text; one that was right has a green edge.
  test "a phone shows a security's tabs whole", %{found: found} do
    assert found["phone"] == %{"rows" => 9, "wrong" => []}
  end

  # User story (WCAG 2.4.3 and 2.4.11; #801, #920, #1166; Sprint 29 N4; the
  # closing act of Sprint 17, D2):
  # As the operator using the keyboard,
  # I want the focus where the answer is, and a refused field marked,
  # so that I go on from there and not from the page's start.
  #
  # Acceptance criteria:
  # - A note the server brings into view stops 12 px below the top bar and
  #   takes the focus, with its ring.
  # - After the last manual quote is released, whose button went with it, the
  #   focus is on the answer's dismiss, and after that on the tab.
  # - The custom range's popover closes on Esc, on Cancel and once a range is
  #   applied, and gives the focus to its trigger.
  # - An answer nobody dismissed is still there a minute later (#566).
  # - A headline the research log refuses has a red edge, in the log's own
  #   form and in the one that takes a story into it.
  test "the focus lands where the answer is", %{found: found} do
    assert found["focus"] == %{"rows" => 9, "wrong" => []}
  end

  # One security with everything its tabs draw: closes for a hundred days, two
  # of them entered by hand; a trade over a year with a gain and one of a month
  # with a loss, two sales of shares no buy was recorded for, a lot at no
  # price, a call that was right and one that was not, and a story. Beside it a
  # security delivered in at no price, and two bonds whose quotes and bookings
  # are on two scales.
  defp world! do
    today = Clock.today()
    ago = &Date.add(today, -&1)
    world = base_world()

    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Nordwind Industrie AG",
        currency_code: "EUR",
        asset_class: "equity",
        provider: "portfolio_performance"
      })

    closes =
      for day <- 0..100,
          do: %{date: ago.(day), close: "#{160 - day}", source: "portfolio_performance"}

    {:ok, _count} = Quotes.upsert_many(security.id, closes)

    {:ok, _count} =
      Quotes.upsert_authored(
        Actor.owner_ui(),
        security.id,
        for(day <- [5, 4], do: %{"date" => Date.to_iso8601(ago.(day)), "close" => "151.50"})
      )

    buy!(world, security, quantity: "10", price: "40", date: ago.(800))
    sell!(world, security, quantity: "10", price: "100", date: ago.(60))
    buy!(world, security, quantity: "4", price: "110", date: ago.(50))
    sell!(world, security, quantity: "4", price: "105", date: ago.(20))
    deliver_untraded!(world, security, "5", date: ago.(15))
    sell!(world, security, quantity: "2", price: "145", date: ago.(12))
    sell!(world, security, quantity: "3", price: "146", date: ago.(9))
    buy!(world, security, quantity: "6", price: "0", date: ago.(3))

    {:ok, made_at} = DateTime.new(ago.(90), ~T[12:00:00.000000], "Etc/UTC")

    for direction <- ["outperform", "underperform"] do
      {:ok, _prediction} =
        Predictions.create_prediction(
          Actor.owner_ui(),
          %{
            "security_id" => security.id,
            "direction" => direction,
            "probability" => "0.70",
            "benchmark" => "rate:0",
            "resolves_on" => Date.to_iso8601(ago.(10))
          },
          now: made_at
        )
    end

    story!(security, title: "Nordwind Industrie AG reports synthetic results")

    delivered = create_security!(name: "Fennwick Labs AG", ticker: "FWL")
    deliver_untraded!(world, delivered, "15", date: ago.(40))
    put_quote!(delivered, today, "22.40")

    [bond, _forward] =
      for {name, price, close} <- [
            {"Brackwater Anleihe 2031", "98.4", "0.981"},
            {"Ostsee Hafen 2029", "0.985", "97.25"}
          ] do
        {:ok, bond} =
          Catalog.create_security(Actor.owner_ui(), %{
            name: name,
            currency_code: "EUR",
            asset_class: "bond",
            coupon_rate: "3.0",
            coupon_frequency: "annual",
            maturity_date: ~D[2031-06-15],
            face_value: "1000"
          })

        buy!(world, bond, quantity: "100", price: price, date: ago.(200))
        put_quote!(bond, today, close)
        bond
      end

    %{security: security.id, delivered: delivered.id, bond: bond.id}
  end
end
