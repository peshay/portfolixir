defmodule Portfolixir.Dashboards.NoAtomTest do
  # ADR-0062 §1 and §11, AGENTS.md "Never create atoms from external input": a
  # layout and a write's attributes come from the screen and from the API.
  #
  # async: false -- the atom table is the VM's, and the synchronous modules run
  # after every asynchronous one, so no other test makes atoms while this counts.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [atoms_made: 1]
  import Portfolixir.WorldFixtures, only: [unique: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets

  @item %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 1}
  @today ~D[2026-11-21]

  # Names nothing else holds: no atom of them can exist yet.
  defp keys, do: Map.new(1..3, &{unique("key"), &1})

  # What a layout's one item is sent with, made anew at every call.
  @spec items() :: [{String.t(), (-> map())}]
  defp items do
    [
      {"a kind", fn -> %{@item | "kind" => unique("kind")} end},
      {"a size", fn -> %{@item | "size" => unique("size")} end},
      {"an item's keys", fn -> Map.merge(@item, keys()) end},
      {"an item's key that is no text", fn -> Map.put(@item, {:key, unique("key")}, 1) end},
      {"a setting's keys", fn -> Map.put(@item, "settings", keys()) end},
      {"a period", fn -> Map.put(@item, "settings", %{"period" => unique("period")}) end}
    ]
  end

  # User story:
  # As the operator,
  # I want unknown widget kinds, sizes, keys, periods, attributes and templates
  # refused without an atom made of them,
  # so that an agent or a crafted request cannot fill the VM's atom table
  # through the dashboards.
  test "an unknown name makes no atom, wherever a dashboard's read or write takes one" do
    agent = Actor.api_token_rw("mcp")

    layouts =
      Enum.flat_map(items(), fn {name, item} ->
        [
          {"#{name}, checked",
           fn -> assert {:error, _refusal} = Dashboards.validate_layout([item.()]) end},
          {"#{name}, stored",
           fn ->
             attrs = %{"name" => "N", "layout" => [item.()]}
             assert {:error, %Ecto.Changeset{}} = Dashboards.create_dashboard(agent, attrs)
           end}
        ]
      end)

    writes = [
      {"a create's attributes",
       fn ->
         keys = keys()

         assert {:error, {:unknown_fields, refused}} =
                  Dashboards.create_dashboard(agent, Map.put(keys, "name", "N"))

         # Every one of them is named, as the text it was sent as.
         assert Map.keys(refused) == Map.keys(keys)
       end},
      {"a replace's attributes",
       fn ->
         attrs = Map.put(keys(), {:key, unique("key")}, 1)
         assert {:error, {:unknown_fields, _}} = Dashboards.replace_dashboard(agent, 1, attrs)
       end},
      {"an update's attributes",
       fn ->
         assert {:error, {:unknown_fields, _}} = Dashboards.update_dashboard(agent, 1, keys())
       end},
      {"a copy's attributes",
       fn ->
         assert {:error, {:unknown_fields, _}} =
                  Dashboards.copy_template(agent, "overview", keys())
       end},
      {"a copy's template",
       fn ->
         assert {:error, :not_found} = Dashboards.copy_template(agent, unique("template"), %{})
       end}
    ]

    reads = [
      {"a template read", fn -> assert :error = Dashboards.fetch_template(unique("key")) end},
      {"a widget read", fn -> assert :error = Dashboards.fetch_widget(unique("kind")) end},
      {"a widget's title", fn -> assert Widgets.title(unique("kind")) == nil end},
      {"a kind asked for its periods",
       fn -> refute Widgets.takes_period?(unique("kind"), "1y") end},
      {"a kind asked for a period",
       fn -> refute Widgets.takes_period?("movers", unique("period")) end},
      {"the source of a kind",
       fn ->
         assert {:error, :unknown_kind} = Widgets.source_params(unique("kind"), "1y", @today)
       end},
      {"the source over a period",
       fn ->
         assert {:error, :unknown_period} =
                  Widgets.source_params("movers", unique("period"), @today)
       end}
    ]

    made = for {name, call} <- layouts ++ writes ++ reads, do: {name, atoms_made(call)}

    assert Enum.reject(made, fn {_name, atoms} -> atoms == 0 end) == []
    assert Dashboards.list_dashboards() == []
  end
end
