defmodule PortfolixirWeb.SecurityTwinsLiveTest do
  # Two securities under one name are told apart wherever a page lists or
  # offers them: in the securities list, the booking drawer, the rule dialog
  # and the names of the row menus. What tells them apart is
  # security_names_test. Every name and identifier is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1]

  import PortfolixirWeb.BookingDrawer, only: [choices: 2, record: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, open: 2, texts: 2]

  # ISINs are unique instance-wide, and async modules write at the same time:
  # an ISIN another module also writes makes one test wait for the other's
  # uncommitted row. These two are this module's own.
  @isin_old "XSEXMPL40031"
  @isin_new "XSEXMPL40049"

  setup do
    world = base_world()
    pinecrest = [name: "Pinecrest Utilities SA", ticker: "PUSA"]
    old = create_security!([isin: @isin_old] ++ pinecrest)
    new = create_security!([isin: @isin_new] ++ pinecrest)
    unique = create_security!(name: "Orchid Bay Pharmaceuticals plc", ticker: "OBP")

    [old_buy, new_buy, unique_buy] =
      for security <- [old, new, unique], do: buy!(world, security, date: ~D[2026-01-05])

    %{
      rows: [{old, old_buy}, {new, new_buy}, {unique, unique_buy}],
      ids: Enum.map([old, new, unique], &to_string(&1.id))
    }
  end

  # User story:
  # As the operator writing a rule about one of two twins,
  # I want the subject list to say which is which,
  # so that the rule reads the security I meant.
  test "the rule dialog's subjects tell twins apart", %{conn: conn} do
    view = open(conn, "/risk")
    view |> element("#policy-rules button", "New rule") |> render_click()
    view |> form("#policy-rule-form", rule: %{measure: "weight"}) |> render_change()

    subjects = texts(view, "select[name='rule[subject]'] option")

    assert Enum.filter(subjects, &(&1 =~ ~r/Pinecrest|Orchid/)) == [
             "Orchid Bay Pharmaceuticals plc",
             "Pinecrest Utilities SA · #{@isin_old}",
             "Pinecrest Utilities SA · #{@isin_new}"
           ]
  end

  # User story:
  # As the operator booking into one of two twins,
  # I want the security list of the booking drawer to say which is which,
  # so that the booking lands on the security I meant.
  test "the booking drawer's securities tell twins apart",
       %{conn: conn, ids: [old, new, unique]} do
    offered = conn |> open("/transactions") |> record() |> choices(:security_id) |> Map.new()

    assert offered[old] == "Pinecrest Utilities SA (PUSA) · #{@isin_old}"
    assert offered[new] == "Pinecrest Utilities SA (PUSA) · #{@isin_new}"
    assert offered[unique] == "Orchid Bay Pharmaceuticals plc (OBP)"
  end

  # User story:
  # As an operator using a screen reader on a list that holds two twins,
  # I want each row's menu named after its own security,
  # so that no two menus of a page carry one name.
  test "the row menus of twins carry different names", %{conn: conn, rows: rows} do
    list = open(conn, "/securities")
    history = open(conn, "/transactions")

    names = [
      "Pinecrest Utilities SA · #{@isin_old}",
      "Pinecrest Utilities SA · #{@isin_new}",
      "Orchid Bay Pharmaceuticals plc"
    ]

    for {{security, buy}, name} <- Enum.zip(rows, names) do
      assert attribute(list, "#row-kebab-#{security.id}", "aria-label") == "Actions for #{name}"

      assert attribute(history, "#tx-kebab-#{buy.id}", "aria-label") ==
               "Actions for Buy, #{name}, 2026-01-05"
    end
  end
end
