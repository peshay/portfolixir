defmodule PortfolixirWeb.ChangedSinceViewTest do
  # The human view of the `?since=` delta read on its two lists: the address
  # carries the API's parameter, with its meaning. Which values it reads is
  # components/changed_since_test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, create_security!: 1, deposit!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, text: 2]

  @long_ago ~N[2026-01-02 08:00:00]

  # User story (#731):
  # As a local portfolio maintainer,
  # I want the transaction history to answer "what changed since <cut>?" from
  # the same `since` the agent polls with,
  # so that I can see the delta the agent saw, without mistaking it for a
  # complete picture.
  #
  # Acceptance criteria:
  # - Only bookings changed after the cut are listed: the instant of the
  #   record's change counts, not the booking date. The API's read of the
  #   same `since` answers the same bookings.
  # - The page says so, and that deletions are not shown.
  test "the history keeps the bookings changed after the cut", %{conn: conn} do
    world = base_world()
    overwrite!(deposit!(world, "100", ~D[2026-06-02]), updated_at: @long_ago)
    changed = deposit!(world, "250", ~D[2026-01-03])

    {:ok, view, _html} = live(conn, "/transactions?since=2026-02-01")

    assert view |> document() |> Floki.attribute("tr[data-transaction]", "data-transaction") ==
             [to_string(changed.id)]

    assert Enum.map(api_data("/api/v1/transactions", since: "2026-02-01"), & &1["id"]) ==
             [changed.id]

    note = text(view, "#transaction-since-note")
    assert note =~ "2026-02-01"
    assert note =~ "Deletions are not shown"
    assert note =~ "not booking date"
  end

  # User story (#731):
  # As a local portfolio maintainer,
  # I want the securities list to answer "what changed since <cut>?",
  # so that a catalog sync's delta is visible to me, not only to the agent.
  #
  # Acceptance criteria:
  # - Only securities changed after the cut are listed; the page says that
  #   deletions are not shown.
  # - The cut survives the list's other filters: it is part of the address.
  # - A garbled cut lists every security and says nothing.
  test "the securities list keeps the securities changed after the cut", %{conn: conn} do
    unchanged =
      overwrite!(create_security!(name: "Old Equity", ticker: "OLD"), updated_at: @long_ago)

    changed = create_security!(name: "New Equity", ticker: "NEW")

    {:ok, view, _html} = live(conn, "/securities?since=2026-02-01")
    assert has_element?(view, "#security-row-#{changed.id}")
    refute has_element?(view, "#security-row-#{unchanged.id}")

    note = text(view, "#securities-since-note")
    assert note =~ "2026-02-01"
    assert note =~ "Deletions are not shown"

    view |> element("#sec-chip-held") |> render_click()
    assert assert_patch(view) =~ "since=2026-02-01"

    {:ok, view, _html} = live(conn, "/securities?since=lots")
    assert has_element?(view, "#security-row-#{unchanged.id}")
    refute has_element?(view, "#securities-since-note")
  end

  # User story (#731):
  # As a local portfolio maintainer,
  # I want one-tap presets for the cut, the same control on both lists,
  # so that "what changed this week?" does not require me to type a
  # timestamp.
  #
  # Acceptance criteria:
  # - A chip puts its day into the address, so the view stays shareable, and
  #   reads as pressed; pressed again it takes the day out.
  # - The chips stand labelled among the list's other filters (#790).
  for {path, bar, chip, days} <- [
        {"/transactions", "#transaction-chips", "7d", 7},
        {"/securities", "#securities-filter-chips", "30d", 30}
      ] do
    test "a chip on #{path} puts its day into the address and takes it out", %{conn: conn} do
      chip = "#changed-since-chips-#{unquote(chip)}"
      day = Date.utc_today() |> Date.add(-unquote(days)) |> Date.to_iso8601()
      if unquote(path) == "/transactions", do: deposit!(base_world(), "100", ~D[2026-01-02])

      {:ok, view, _html} = live(conn, unquote(path))
      assert has_element?(view, unquote(bar) <> " .control-bar__label", "Changed since")

      view |> element(chip) |> render_click()
      assert assert_patch(view) =~ "since=#{day}"
      assert attribute(view, chip, "aria-pressed") == "true"

      view |> element(chip) |> render_click()
      refute assert_patch(view) =~ "since="
      assert attribute(view, chip, "aria-pressed") == "false"
    end
  end
end
