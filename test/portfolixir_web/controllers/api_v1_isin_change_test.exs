defmodule PortfolixirWeb.ApiV1IsinChangeTest do
  # Which ISIN may follow which, and what becomes of the former one, is
  # identifier_aliases_test.exs's subject.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog

  # This file's own: one another test writes as well would make the one wait
  # for the other's end (#1018).
  @former "NLEXMPL41035"
  @new "NLEXMPL41043"
  @others "NLEXMPL41050"

  setup do
    %{security: create_security!(name: "Example AG", isin: @former)}
  end

  # User story (ADR-0029 §3):
  # As an API or MCP client whose security got a new ISIN through a corporate
  # action,
  # I want to record the change over the API,
  # so that an export that carries the former ISIN still finds the security.
  #
  # Acceptance criteria:
  # - The answer is the security under its new ISIN, with the former one in its
  #   identifier_aliases, as the security's own read has it.
  # - The alias is journaled under the API's token.
  test "an ISIN change answers the security with its former ISIN", %{security: security} do
    mark = journal_mark()
    change = %{"new_isin" => " nlexmpl41043", "changed_on" => "2026-07-01", "note" => "Merger"}

    changed =
      :post
      |> api_request(change_path(security), %{"isin_change" => change})
      |> json_response(200)
      |> Map.fetch!("data")

    assert %{
             "isin" => @new,
             "identifier_aliases" => [
               %{"former_isin" => @former, "changed_on" => "2026-07-01", "note" => "Merger"}
             ]
           } = changed

    assert api_data("/api/v1/securities/#{security.id}")["identifier_aliases"] ==
             changed["identifier_aliases"]

    assert Enum.map(entries_since(mark), &{&1.resource_type, &1.operation, &1.actor_type}) == [
             {"security_identifier_alias", :create, :api_token_rw},
             {"security", :update, :api_token_rw}
           ]
  end

  # Acceptance criteria:
  # - A new ISIN another security has names that one by its id, never by its
  #   stored name (#965); one whose check digit is another's says what an ISIN
  #   is. Nothing is written.
  test "an ISIN that cannot be the next one is a 422 on new_isin", %{security: security} do
    other = create_security!(name: "Other AG", isin: @others)
    mark = journal_mark()

    for {new_isin, message} <- [
          {@others, "is already the current ISIN of security ##{other.id}"},
          {"NLEXMPL41044",
           "is not an ISIN (two letters, nine letters or digits and a check digit)"}
        ] do
      body = %{"isin_change" => %{"new_isin" => new_isin}}
      answer = :post |> api_request(change_path(security), body) |> json_response(422)
      assert {new_isin, answer} == {new_isin, %{"errors" => %{"new_isin" => [message]}}}
    end

    assert entries_since(mark) == []
  end

  # User story (ADR-0029 §3, an alias can be corrected):
  # As an API or MCP client who recorded an ISIN change by mistake,
  # I want to delete the former ISIN again,
  # so that no import finds the security by it.
  #
  # Acceptance criteria:
  # - Deleting an alias answers 204 and is journaled under the API's token.
  # - An alias of another security, a malformed id and one that is gone answer
  #   404 and delete nothing; so does a change of an unknown security.
  test "a former ISIN is deleted, and only through its own security", %{security: security} do
    other = create_security!(name: "Other AG", isin: @others)

    {:ok, %{alias: %{id: alias_id}}} =
      Catalog.record_isin_change(Actor.owner_ui(), security, @new)

    own = "/api/v1/securities/#{security.id}/identifier_aliases/"
    mark = journal_mark()

    for {method, path, body} <- [
          {:delete, "/api/v1/securities/#{other.id}/identifier_aliases/#{alias_id}", %{}},
          {:delete, own <> "not-a-number", %{}},
          {:post, "/api/v1/securities/999999999/isin-change",
           %{"isin_change" => %{"new_isin" => @others}}}
        ] do
      answer = method |> api_request(path, body) |> json_response(404)
      assert {path, answer} == {path, %{"errors" => %{"detail" => "not found"}}}
    end

    assert entries_since(mark) == []

    assert :delete |> api_request(own <> "#{alias_id}") |> response(204)
    assert Catalog.list_identifier_aliases(security) == []

    assert [%{resource_type: "security_identifier_alias", operation: :delete} = entry] =
             entries_since(mark)

    assert entry.actor_type == :api_token_rw
    assert :delete |> api_request(own <> "#{alias_id}") |> json_response(404)
  end

  defp change_path(security), do: "/api/v1/securities/#{security.id}/isin-change"
end
