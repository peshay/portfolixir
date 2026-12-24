defmodule PortfolixirWeb.ApiV1ContractTest do
  # ADR-0044 §8 (issue #752): the contract-version read over the API. What the
  # manifest names is held against the router and the companion in
  # api_v1_contract_meta_test.exs; what a past entry says is not asserted.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_errors: 1]

  alias PortfolixirWeb.Api.V1.Contract

  # What an agent is served of an entry. The manifest's prompts are not among
  # it: they are the companion's and change with its own list.
  @served ~w(version summary endpoints tools parameters removed_endpoints removed_tools)a

  # User story (ADR-0044 §8, issue #752):
  # As the operating agent,
  # I want one cheap read that says what the surface offers and when it last
  # changed, pollable with since=,
  # so that a capability shipped for me is not invisible until my next
  # requirements edition asks for it again.
  #
  # Acceptance criteria:
  # - GET /api/v1/contract answers version, last_changed_at, the totals and
  #   every entry of the manifest, newest first and field by field.
  # - since=<date> narrows to the entries strictly after it and answers
  #   changed; a since at or after last_changed_at answers changed: false and
  #   no entries; a blank one is no since; one that is no date is a 422.
  test "the read serves the whole manifest, newest first" do
    data = api_data("/api/v1/contract")

    assert data["entries"] == served(Contract.entries())
    assert data["version"] == Contract.version()
    assert data["last_changed_at"] == Date.to_iso8601(Contract.last_changed_at())
    assert data["endpoints_total"] == MapSet.size(Contract.endpoints())
    assert data["tools_total"] == MapSet.size(Contract.tools())
    assert data["changed"] == true
    assert data["since"] == nil
    assert data["contract_note"] =~ "Poll with since=<last_changed_at you stored>"
  end

  test "since= answers the entries dated after it, and refuses what is no date" do
    entries = Contract.entries()
    last = Contract.last_changed_at()
    first = List.last(entries).date
    dated_last = Enum.take_while(entries, &(&1.date == last))
    after_first = Enum.reject(entries, &(&1.date == first))

    rows = [
      {"the day of the last change", "since=#{last}", {false, "#{last}", []}},
      {"a day after it", "since=#{Date.add(last, 1)}", {false, "#{Date.add(last, 1)}", []}},
      {"the day before it", "since=#{Date.add(last, -1)}",
       {true, "#{Date.add(last, -1)}", versions(dated_last)}},
      {"the first entry's day", "since=#{first}", {true, "#{first}", versions(after_first)}},
      {"blank", "since=", {true, nil, versions(entries)}}
    ]

    answers =
      for {name, query, _answer} <- rows do
        data = api_data("/api/v1/contract?" <> query)

        {name, query,
         {data["changed"], data["since"], Enum.map(data["entries"], & &1["version"])}}
      end

    assert answers == rows

    for query <- ["since=yesterday", "since=2026-02-30", "since[]=2026-01-01"] do
      assert api_errors("/api/v1/contract?" <> query) == %{"since" => ["is invalid"]}, query
    end
  end

  defp versions(entries), do: Enum.map(entries, & &1.version)

  # The entries as JSON carries them, a date as its ISO text.
  defp served(entries) do
    for entry <- entries do
      entry
      |> Map.take(@served)
      |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
      |> Map.put("date", Date.to_iso8601(entry.date))
    end
  end
end
