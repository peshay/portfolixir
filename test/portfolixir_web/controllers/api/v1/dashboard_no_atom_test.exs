defmodule PortfolixirWeb.Api.V1.DashboardNoAtomTest do
  # ADR-0062 §11, AGENTS.md "Never create atoms from external input", at the
  # dashboard routes; `Portfolixir.Dashboards.NoAtomTest` counts below them.
  #
  # async: false -- the atom table is the VM's, and the synchronous modules run
  # after every asynchronous one, so no other test makes atoms while this counts.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.Assertions, only: [atoms_made: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2]
  import Portfolixir.WorldFixtures, only: [unique: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_request: 3]

  alias Portfolixir.Dashboards

  @dashboards "/api/v1/dashboards"
  @item %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 1}

  # Names nothing else holds: no atom of them can exist yet.
  defp keys, do: Map.new(1..3, &{unique("key"), &1})

  defp create(attrs), do: api_request(:post, @dashboards, %{"dashboard" => attrs})
  defp create_with(item), do: create(%{"name" => "N", "layout" => [item]})
  defp read(path, params \\ %{}), do: get(api_conn(), path, params)
  defp template, do: @dashboards <> "/template:" <> URI.encode(unique("template"))

  # User story (ADR-0062 §11):
  # As the operator,
  # I want a request with keys no dashboard route takes, or a kind or template no
  # release has, refused without an atom made of them,
  # so that a crafted request cannot fill the VM's atom table.
  test "no dashboard route makes an atom of an unknown key, kind or template" do
    stored = dashboard!("Fest", [])
    path = "#{@dashboards}/#{stored.id}"

    requests = [
      {"a create, beside its wrapper", 422,
       fn ->
         api_request(:post, @dashboards, Map.put(keys(), "dashboard", %{"name" => "N"}))
       end},
      {"a create", 422, fn -> create(Map.put(keys(), "name", "N")) end},
      {"a create's item", 422, fn -> create_with(Map.merge(@item, keys())) end},
      {"a create's setting", 422, fn -> create_with(Map.put(@item, "settings", keys())) end},
      {"a create's kind", 422, fn -> create_with(%{@item | "kind" => unique("kind")}) end},
      {"a copy's template", 422, fn -> create(%{"template" => unique("template")}) end},
      {"a replace", 422,
       fn ->
         attrs = Map.merge(keys(), %{"name" => "N", "layout" => [], "lock_version" => 1})
         api_request(:put, path, %{"dashboard" => attrs})
       end},
      {"a replace of a template", 422,
       fn -> api_request(:put, template(), %{"dashboard" => keys()}) end},
      {"an update", 422,
       fn -> api_request(:patch, path, %{"dashboard" => Map.put(keys(), "name", "N")}) end},
      {"a delete", 422, fn -> api_request(:delete, path, keys()) end},
      {"the list", 422, fn -> read(@dashboards, keys()) end},
      {"one dashboard", 422, fn -> read(path, keys()) end},
      {"one template", 404, fn -> read(template()) end},
      {"the catalogue", 422, fn -> read("/api/v1/widgets", keys()) end}
    ]

    made =
      for {name, status, send} <- requests,
          do: {name, atoms_made(fn -> assert send.().status == status, name end)}

    assert Enum.reject(made, fn {_name, atoms} -> atoms == 0 end) == []
    assert [%{name: "Fest", lock_version: 1}] = Dashboards.list_dashboards()
  end
end
