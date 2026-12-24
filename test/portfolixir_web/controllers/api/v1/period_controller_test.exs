defmodule PortfolixirWeb.Api.V1.PeriodControllerTest do
  # The stored periods over the API (ADR-0062, amendment of 2026-11-25, point
  # 6): GET, POST, PUT and DELETE /api/v1/periods, the quick choice, and a
  # dashboard's pin on one. Which names, spans and keys are refused stands in
  # saved_periods_test and quick_choice_test; `saved:<id>` on the performance
  # reads in api_v1_period_keys_test.
  #
  # group: :dashboards -- every module that creates a period or a dashboard
  # joins it (the creates' count locks, `Portfolixir.LockTable` rows 30, 31).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Periods

  defp entries, do: Journal.list_entries(resource_type: "period", order: :asc)

  defp create!(name, from) do
    {:ok, period} = Periods.create_saved(Actor.owner_ui(), %{"name" => name, "from" => from})
    period
  end

  # User story:
  # As the agent the operator runs,
  # I want to list, create, change and delete the operator's own periods,
  # so that „Sommer 2026“ the agent made is the operator's choice on every
  # device, and a change I make reaches every widget pinned to it.
  #
  # Acceptance criteria:
  # - POST {period: {name, from, to?}} answers 201 with id, key
  #   (saved:<id>), name, from, to (null: until today) and lock_version 1;
  #   journaled under the token.
  # - GET lists them in the order made; PUT {period: {name, from, to,
  #   lock_version}} replaces, a stale lock_version answers 409 with
  #   errors.stored; DELETE answers 204.
  # - An unknown id answers 404.
  test "a period is created, listed, replaced and deleted, journaled under the token" do
    %{"data" => created} =
      :post
      |> api_request("/api/v1/periods", %{
        "period" => %{"name" => "Seit Umschichtung", "from" => "2025-03-01"}
      })
      |> json_response(201)

    id = created["id"]

    assert created == %{
             "id" => id,
             "key" => "saved:#{id}",
             "name" => "Seit Umschichtung",
             "from" => "2025-03-01",
             "to" => nil,
             "lock_version" => 1
           }

    assert [%{operation: :create, actor_type: :api_token_rw}] = entries()
    assert api_data("/api/v1/periods") == [created]

    replace = fn attrs ->
      period = Map.merge(%{"name" => "Seit April", "from" => "2025-04-01", "to" => nil}, attrs)
      api_request(:put, "/api/v1/periods/#{id}", %{"period" => period})
    end

    %{"data" => replaced} =
      %{"to" => "2025-12-31", "lock_version" => 1} |> replace.() |> json_response(200)

    assert replaced ==
             Map.merge(created, %{
               "name" => "Seit April",
               "from" => "2025-04-01",
               "to" => "2025-12-31",
               "lock_version" => 2
             })

    assert %{"errors" => %{"code" => "stale", "stored" => ^replaced}} =
             %{"lock_version" => 1} |> replace.() |> json_response(409)

    assert :delete |> api_request("/api/v1/periods/#{id}") |> response(204)
    assert api_data("/api/v1/periods") == []
    assert :delete |> api_request("/api/v1/periods/#{id}") |> json_response(404)
    assert %{"lock_version" => 2} |> replace.() |> json_response(404)

    assert Enum.map(entries(), & &1.operation) == [:create, :update, :delete]
  end

  # User story:
  # As the agent the operator runs,
  # I want a write that cannot be a period refused at its field,
  # so that I can correct it instead of finding a period I did not mean.
  #
  # Acceptance criteria:
  # - A field the period refuses, a key the write does not take, in the body or
  #   in the query, and the 51st period answer 422; nothing is written.
  test "a refused write names its field and writes nothing" do
    refused = fn path, attrs ->
      period = Map.merge(%{"name" => "Synthetic", "from" => "2025-01-01"}, attrs)

      %{"errors" => errors} =
        :post |> api_request(path, %{"period" => period}) |> json_response(422)

      errors
    end

    assert %{"to" => [_]} = refused.("/api/v1/periods", %{"to" => "2024-12-31"})
    assert %{"lock_version" => [_]} = refused.("/api/v1/periods", %{"lock_version" => 1})
    assert %{"color" => [_]} = refused.("/api/v1/periods?color=red", %{})
    assert {Periods.list_saved(), entries()} == {[], []}

    for n <- 1..50, do: create!("Synthetic #{n}", "2025-01-01")
    assert %{"code" => "too_many_periods"} = refused.("/api/v1/periods", %{})
  end

  # User story (T3):
  # As the agent the operator runs,
  # I want to read and set the quick choice of the dashboard's top bar,
  # so that „leg Vorquartal in die Schnellwahl“ is one call, on every
  # device the operator uses.
  #
  # Acceptance criteria:
  # - GET /api/v1/periods/quick answers keys (the default 1w mtd ytd 1y
  #   max while none is stored), default, dropped and max (6).
  # - PUT /api/v1/periods/quick {quick: {keys}} stores up to six keys,
  #   saved:<id> of a stored period among them, and answers the choice;
  #   journaled as a setting under the token.
  # - Keys the choice refuses, a field the write does not take, and a body
  #   without the `quick` object answer 422 naming it, writing nothing.
  # - A deleted period's key drops from the read and is named under
  #   dropped.
  test "the quick choice is read and written, a deleted period's key dropped" do
    quick = "/api/v1/periods/quick"

    assert %{"keys" => ~w(1w mtd ytd 1y max), "default" => true, "dropped" => [], "max" => 6} =
             api_data(quick)

    summer = create!("Sommer 2026", "2026-06-01")
    keys = ["1w", "saved:#{summer.id}", "prev_quarter", "1y"]

    assert %{"data" => %{"keys" => ^keys, "default" => false, "dropped" => []}} =
             :put |> api_request(quick, %{"quick" => %{"keys" => keys}}) |> json_response(200)

    assert [%{actor_type: :api_token_rw}] =
             Journal.list_entries(resource_type: "setting")
             |> Enum.filter(&((&1.after || %{})["key"] == "period_quick_choice"))

    # The keys sent beside a missing `quick` are named; with neither, the list
    # it lacks is.
    table = [
      {%{"quick" => %{"keys" => ~w(1w 1w)}}, "keys"},
      {%{"quick" => %{"keys" => ["1w"], "pinned" => true}}, "pinned"},
      {%{"keys" => ["1w"]}, "keys"},
      {%{}, "keys"}
    ]

    for {body, field} <- table do
      assert %{"errors" => %{^field => [_ | _]}} =
               :put |> api_request(quick, body) |> json_response(422),
             inspect(body)
    end

    assert api_data(quick)["keys"] == keys

    {:ok, _} = Periods.delete_saved(Actor.owner_ui(), summer.id)
    dropped = ["saved:#{summer.id}"]
    assert %{"keys" => ~w(1w prev_quarter 1y), "dropped" => ^dropped} = api_data(quick)
  end

  # User story (T5):
  # As the agent composing a dashboard,
  # I want a pin on the operator's own period by its key, and one that
  # names no period refused with its reason,
  # so that a widget is never pinned to a period that is not there.
  #
  # Acceptance criteria:
  # - POST /api/v1/dashboards with settings.period saved:<id> of a stored
  #   period stores it as sent; saved:<id> of none answers 422 with
  #   layout_item {index, field: settings.period, reason: unknown_period}.
  test "a dashboard pins an own period by its key, one of no period refused" do
    own = create!("Seit Juli", "2025-07-01")

    post = fn key ->
      settings = %{"period" => key}
      item = %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1}
      layout = [Map.put(item, "settings", settings)]
      dashboard = %{"name" => "Pinned", "layout" => layout}
      api_request(:post, "/api/v1/dashboards", %{"dashboard" => dashboard})
    end

    pin = "saved:#{own.id}"

    assert %{"data" => %{"layout" => [%{"settings" => %{"period" => ^pin}}]}} =
             pin |> post.() |> json_response(201)

    assert %{"errors" => %{"layout_item" => refusal}} =
             "saved:#{own.id + 1000}" |> post.() |> json_response(422)

    assert %{"index" => 0, "field" => "settings.period", "reason" => "unknown_period"} = refusal
  end
end
