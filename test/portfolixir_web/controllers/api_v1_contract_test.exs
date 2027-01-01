defmodule PortfolixirWeb.ApiV1ContractTest do
  # ADR-0044 §8 (issue #752): the contract-version read over the API. What the
  # manifest names is held against the router and the companion in
  # api_v1_contract_meta_test.exs; what a past entry says is not asserted.
  use PortfolixirWeb.ConnCase, async: true

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias PortfolixirWeb.Api.V1.Contract

  # What an agent is served of an entry. The manifest's prompts are not among
  # it: they are the companion's and change with its own list.
  @served ~w(version summary endpoints tools parameters removed_endpoints removed_tools)a

  # User story (ADR-0044 §8, issue #752; ADR-0054, amendment of 2027-01-01,
  # point 4; #1524):
  # As the operating agent,
  # I want one cheap read that says what the surface offers and when it last
  # changed, and the whole record only when I ask for it,
  # so that a look at the contract does not cost me the room I need to think.
  #
  # Acceptance criteria:
  # - GET /api/v1/contract answers version, last_changed_at, the totals and
  #   the newest ten entries in one line each, in under 4,000 characters, and
  #   says how to read the rest: entries_total and contract_note.
  # - A line is the entry's own summary, without the numbers of the records it
  #   cites and cut at a word.
  # - entries=all answers every entry of the manifest, newest first and field
  #   by field; entries=summary is the default by name.
  # - since=<date> narrows to the entries strictly after it, whole ones unless
  #   entries=summary asks for their lines, and answers changed; a since at or
  #   after last_changed_at answers changed: false and no entries; a blank one
  #   is no since; one that is no date is a 422, as any other entries is.
  test "without since the read is a summary, one line for each of the newest entries" do
    answer = get(api_conn(), "/api/v1/contract")
    data = json_response(answer, 200)["data"]

    assert String.length(answer.resp_body) < 4_000
    assert data["version"] == Contract.version()
    assert data["last_changed_at"] == Date.to_iso8601(Contract.last_changed_at())
    assert data["endpoints_total"] == MapSet.size(Contract.endpoints())
    assert data["tools_total"] == MapSet.size(Contract.tools())
    assert data["entries_total"] == length(Contract.entries())
    assert data["changed"] == true
    assert data["since"] == nil
    assert data["contract_note"] =~ "since=<last_changed_at you stored>"
    assert data["contract_note"] =~ "entries=all"

    newest = Enum.take(Contract.entries(), 10)
    assert Enum.map(data["entries"], & &1["version"]) == versions(newest)
    assert Enum.map(data["entries"], & &1["date"]) == Enum.map(newest, &Date.to_iso8601(&1.date))

    for entry <- data["entries"] do
      assert Map.keys(entry) == ~w(date summary version)
      assert String.length(entry["summary"]) in 40..180, entry["summary"]
      refute entry["summary"] =~ ~r/ADR-\d|#\d/
    end

    assert data == api_data("/api/v1/contract?entries=summary")
  end

  test "a line cites no record's number and ends at a word" do
    assert Contract.line(
             "Sprint 9 (ADR-0044, E20): the log (append and read) is new, #740; kept (#1, R-2)."
           ) == "Sprint 9: the log (append and read) is new; kept."

    long = Contract.line(String.duplicate("seven letters ", 30))
    assert String.length(long) <= 180
    assert String.ends_with?(long, "letters…") or String.ends_with?(long, "seven…")
  end

  test "entries=all serves the whole manifest, newest first" do
    data = api_data("/api/v1/contract?entries=all")

    assert data["entries"] == served(Contract.entries())
    assert data["entries_total"] == length(Contract.entries())
    assert data["changed"] == true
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
      {"the first entry's day, all of them", "since=#{first}&entries=all",
       {true, "#{first}", versions(after_first)}},
      {"the first entry's day, their lines", "since=#{first}&entries=summary",
       {true, "#{first}", versions(Enum.take(after_first, 10))}},
      {"blank", "since=&entries=", {true, nil, versions(Enum.take(entries, 10))}}
    ]

    answers =
      for {name, query, _answer} <- rows do
        data = api_data("/api/v1/contract?" <> query)

        {name, query,
         {data["changed"], data["since"], Enum.map(data["entries"], & &1["version"])}}
      end

    assert answers == rows

    after_first_day = api_data("/api/v1/contract?since=#{first}")
    assert after_first_day["entries"] == served(after_first)
    assert after_first_day["entries_total"] == length(after_first)

    for query <- ["since=yesterday", "since=2026-02-30", "since[]=2026-01-01"] do
      assert api_errors("/api/v1/contract?" <> query) == %{"since" => ["is invalid"]}, query
    end

    for query <- ["entries=full", "entries=10", "entries[]=all"] do
      assert api_errors("/api/v1/contract?" <> query) ==
               %{"entries" => ["must be summary or all"]},
             query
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
