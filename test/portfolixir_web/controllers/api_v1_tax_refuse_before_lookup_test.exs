defmodule PortfolixirWeb.ApiV1TaxRefuseBeforeLookupTest do
  use PortfolixirWeb.ConnCase, async: true

  import ExUnit.CaptureLog, only: [with_log: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Repo
  alias Portfolixir.Tax
  alias Portfolixir.Tax.Parameters
  alias Portfolixir.Tax.Profile
  alias Portfolixir.Tax.StatementSnapshot

  @parameters %{
    "capital_gains_tax_rate" => "0.25",
    "solidarity_surcharge_rate" => "0.055",
    "saver_allowance_single" => "1000",
    "saver_allowance_joint" => "2000"
  }

  # What a client sends for a field it has no value for.
  @not_a_value [{"null", nil}, {"empty", ""}, {"spaces", "  "}]

  defp api_conn do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  # What a client gets. `{:answered, status, body}` when the controller
  # answered; `{:raised, sent_status, exception, message}` when the request
  # raised and the endpoint's render_errors sent the error page instead. The
  # sent status is read from the test adapter's message, the way
  # Phoenix.ConnTest.assert_error_sent/2 reads it.
  defp outcome(verb, path, body) do
    discard_sent()

    {result, _log} =
      with_log(fn ->
        try do
          conn =
            Phoenix.ConnTest.dispatch(api_conn(), @endpoint, verb, path, Jason.encode!(body))

          {:answered, conn.status, Jason.decode!(conn.resp_body)}
        rescue
          exception ->
            {:raised, sent_response(), exception.__struct__,
             exception |> Exception.message() |> String.slice(0, 120)}
        end
      end)

    discard_sent()
    result
  end

  defp sent_response do
    receive do
      {ref, {status, _headers, body}} when is_reference(ref) -> {status, body}
    after
      0 -> :nothing_sent
    end
  end

  defp discard_sent do
    receive do
      {ref, {_status, _headers, _body}} when is_reference(ref) -> discard_sent()
      {:plug_conn, :sent} -> discard_sent()
    after
      0 -> :ok
    end
  end

  defp snapshot(holder) do
    %{
      "statement_snapshot" => %{
        "institution" => "Example Bank",
        "holder" => holder,
        "tax_year" => 2025,
        "as_of" => "2025-12-31"
      }
    }
  end

  defp profile!(attrs) do
    {:ok, profile} = Tax.create_profile(Actor.owner_ui(), Map.put(attrs, :holder, "Guest"))
    {:ok, stored} = Tax.fetch_profile(profile.id)
    stored
  end

  defp snapshot!(attrs) do
    attrs =
      Map.merge(
        %{institution: "Example Bank", holder: "Guest", tax_year: 2025, as_of: ~D[2025-12-31]},
        attrs
      )

    {:ok, snapshot} = Tax.create_snapshot(Actor.owner_ui(), attrs, today: ~D[2026-01-15])
    {:ok, stored} = Tax.fetch_snapshot(snapshot.id)
    stored
  end

  # User story (security review 2026-10-12, H36):
  # As the agent recording tax parameters and statement snapshots,
  # I want a value the database cannot hold answered with a field error,
  # so that a bad holder, jurisdiction or year costs me a 422 naming it,
  # never a server error.
  #
  # Acceptance criteria:
  # - A tax year past the int4 range and a NUL in the jurisdiction answer
  #   422 naming the field on PUT /tax/parameters, and nothing is stored.
  # - A NUL in a statement snapshot's holder answers 422 naming holder, and
  #   nothing is stored.
  # - The neighbouring guards keep their answers, and a plain snapshot is
  #   recorded.
  test "PUT /tax/parameters with a tax_year past int4 answers 422 naming tax_year" do
    before = Repo.aggregate(Parameters, :count)
    body = %{"parameters" => Map.put(@parameters, "tax_year", 99_999_999_999)}

    assert {:answered, 422, %{"errors" => %{"tax_year" => _}}} =
             outcome(:put, "/api/v1/tax/parameters", body)

    assert Repo.aggregate(Parameters, :count) == before
  end

  # With an ordinary year, so a lookup would run.
  test "PUT /tax/parameters with a NUL jurisdiction answers 422 naming jurisdiction" do
    before = Repo.aggregate(Parameters, :count)

    body = %{
      "parameters" => Map.merge(@parameters, %{"jurisdiction" => "\u0000", "tax_year" => 2031})
    }

    assert {:answered, 422, %{"errors" => %{"jurisdiction" => _}}} =
             outcome(:put, "/api/v1/tax/parameters", body)

    assert Repo.aggregate(Parameters, :count) == before
  end

  # No church_tax_rate, so a profile lookup would run.
  test "POST /tax/statement_snapshots with a NUL in holder answers 422 naming holder" do
    before = Repo.aggregate(StatementSnapshot, :count)

    assert {:answered, 422, %{"errors" => %{"holder" => _}}} =
             outcome(:post, "/api/v1/tax/statement_snapshots", snapshot("Guest\u0000"))

    assert Repo.aggregate(StatementSnapshot, :count) == before
  end

  # User story:
  # As the agent recording or correcting a tax profile,
  # I want a null or a blank in a field the profile cannot be without answered
  # with an error on that field,
  # so that I correct my request instead of meeting a bare 500 or finding a
  # default over the taxpayer's stored rate.
  #
  # Acceptance criteria:
  # - A null, an empty string or one of spaces in holder, jurisdiction,
  #   church_tax_liable, church_tax_rate or assessment_type answers 422 naming
  #   the field, on POST and on PATCH, of a stored profile that is liable and
  #   of one that is not.
  # - A liability that could not be read is the only error: the rate beside it
  #   is not judged against a liability nobody sent.
  # - Nothing is stored, changed or journaled.
  # - Left out, a field still takes its default on a new profile and is kept on
  #   a correction.
  test "a tax profile with a null or blank field it needs answers 422 naming it" do
    path = "/api/v1/tax/profiles"
    new = %{"holder" => "Guest", "valid_from" => "2026-01-01"}

    plain = profile!(%{valid_from: ~D[2020-01-01]})

    liable =
      profile!(%{
        valid_from: ~D[2023-01-01],
        church_tax_liable: true,
        church_tax_rate: "0.08",
        assessment_type: "joint"
      })

    blank = ["can't be blank"]

    alone =
      for {field, messages} <- [
            {"holder", blank},
            {"jurisdiction", blank},
            {"church_tax_liable", blank},
            {"church_tax_rate", ["is required"]},
            {"assessment_type", blank}
          ],
          {shape, value} <- @not_a_value,
          do: {"#{field} #{shape}", %{field => value}, %{field => messages}}

    beside = [
      {"church_tax_liable null beside a rate",
       %{"church_tax_liable" => nil, "church_tax_rate" => "0.09"},
       %{"church_tax_liable" => blank}},
      {"church_tax_liable empty beside a rate",
       %{"church_tax_liable" => "", "church_tax_rate" => "0.09"},
       %{"church_tax_liable" => blank}},
      {"church_tax_liable no boolean beside a rate",
       %{"church_tax_liable" => "maybe", "church_tax_rate" => "0.09"},
       %{"church_tax_liable" => ["is invalid"]}},
      {"both null", %{"jurisdiction" => nil, "church_tax_liable" => nil},
       %{"jurisdiction" => blank, "church_tax_liable" => blank}}
    ]

    refused = alone ++ beside

    writes = [
      {"POST", :post, path, new},
      {"PATCH of a not-liable profile", :patch, "#{path}/#{plain.id}", %{}},
      {"PATCH of a liable profile", :patch, "#{path}/#{liable.id}", %{}}
    ]

    journaled = length(Journal.list_entries(resource_type: "tax_profile"))

    otherwise =
      for {write, verb, to, attrs} <- writes,
          {shape, sent, errors} <- refused,
          answer = outcome(verb, to, %{"profile" => Map.merge(attrs, sent)}),
          answer != {:answered, 422, %{"errors" => errors}},
          do: {write, shape, answer}

    assert otherwise == []

    assert Tax.list_profiles("Guest") == [liable, plain]
    assert Repo.aggregate(Profile, :count) == 2
    assert length(Journal.list_entries(resource_type: "tax_profile")) == journaled

    # Left out, on a new profile and on a correction.
    assert {:answered, 201, %{"data" => %{"jurisdiction" => "DE", "church_tax_liable" => false}}} =
             outcome(:post, path, %{"profile" => new})

    assert {:answered, 200,
            %{
              "data" => %{
                "church_tax_liable" => true,
                "church_tax_rate" => "0.09",
                "assessment_type" => "joint"
              }
            }} =
             outcome(:patch, "#{path}/#{liable.id}", %{
               "profile" => %{"church_tax_rate" => "0.09"}
             })
  end

  # User story:
  # As the agent transcribing a statement that leaves a figure out,
  # I want a null or a blank for an amount answered with an error on it,
  # so that I leave the key out instead of meeting a bare 500 or finding a 0
  # over the recorded figure.
  #
  # Acceptance criteria:
  # - A null, an empty string or one of spaces in any of the eleven amounts
  #   answers 422 naming it, on POST and on PATCH, alone and all at once.
  # - The same in holder or institution answers 422 naming it, on both.
  # - An amount or a rate that could not be read is the only error: the
  #   figure beside it is not judged against a value nobody sent.
  # - Nothing is stored, changed or journaled.
  # - Left out, an amount is still 0 on a new statement and kept on a
  #   correction.
  test "a statement with a null or blank field it needs answers 422 naming it" do
    path = "/api/v1/tax/statement_snapshots"
    amounts = Enum.map(StatementSnapshot.money_fields(), &Atom.to_string/1)
    assert length(amounts) == 11

    stored =
      snapshot!(%{
        allowance_granted: "1000",
        allowance_used: "400",
        loss_pot_equities: "2500",
        church_tax_rate: "0.09",
        church_tax_withheld: "72"
      })

    blank = ["can't be blank"]
    invalid = ["is invalid"]

    alone =
      for field <- ["holder", "institution" | amounts],
          {shape, value} <- @not_a_value,
          do: {"#{field} #{shape}", %{field => value}, %{field => blank}}

    beside = [
      {"every amount null", Map.new(amounts, &{&1, nil}), Map.new(amounts, &{&1, blank})},
      {"every amount empty", Map.new(amounts, &{&1, ""}), Map.new(amounts, &{&1, blank})},
      {"allowance_granted null beside an allowance used",
       %{"allowance_granted" => nil, "allowance_used" => "400"}, %{"allowance_granted" => blank}},
      {"allowance_granted empty beside an allowance used",
       %{"allowance_granted" => "", "allowance_used" => "400"}, %{"allowance_granted" => blank}},
      {"allowance_granted no number beside an allowance used",
       %{"allowance_granted" => "n/a", "allowance_used" => "1400"},
       %{"allowance_granted" => invalid}},
      {"church_tax_withheld null at rate 0",
       %{"church_tax_withheld" => nil, "church_tax_rate" => "0"},
       %{"church_tax_withheld" => blank}},
      {"church_tax_rate no number beside church tax withheld",
       %{"church_tax_rate" => "n/a", "church_tax_withheld" => "72"},
       %{"church_tax_rate" => invalid}}
    ]

    refused = alone ++ beside

    writes = [
      {"POST", :post, path, snapshot("Owner")["statement_snapshot"]},
      {"PATCH", :patch, "#{path}/#{stored.id}", %{}}
    ]

    journaled = length(Journal.list_entries(resource_type: "tax_statement_snapshot"))

    otherwise =
      for {write, verb, to, attrs} <- writes,
          {shape, sent, errors} <- refused,
          answer = outcome(verb, to, %{"statement_snapshot" => Map.merge(attrs, sent)}),
          answer != {:answered, 422, %{"errors" => errors}},
          do: {write, shape, answer}

    assert otherwise == []

    assert Tax.list_snapshots() == [stored]
    assert length(Journal.list_entries(resource_type: "tax_statement_snapshot")) == journaled

    # Left out, on a new statement and on a correction.
    assert {:answered, 201, %{"data" => created}} = outcome(:post, path, snapshot("Owner"))
    assert Map.take(created, amounts) == Map.new(amounts, &{&1, "0"})

    assert {:answered, 200,
            %{"data" => %{"allowance_granted" => "1000", "allowance_used" => "500"}}} =
             outcome(:patch, "#{path}/#{stored.id}", %{
               "statement_snapshot" => %{"allowance_used" => "500"}
             })
  end

  test "control: the sibling guards answer 422 and a plain snapshot is recorded" do
    order = fn attrs ->
      %{
        "allowance_order" =>
          Map.merge(
            %{
              "holder" => "Guest",
              "institution" => "Example Bank",
              "tax_year" => 2026,
              "amount_granted" => "100"
            },
            attrs
          )
      }
    end

    # G24: the allowance order never looks up with an invalid changeset.
    assert {:answered, 422, %{"errors" => %{"institution" => _}}} =
             outcome(:put, "/api/v1/tax/allowance_orders", order.(%{"institution" => "\u0000"}))

    assert {:answered, 422, %{"errors" => %{"tax_year" => _}}} =
             outcome(
               :put,
               "/api/v1/tax/allowance_orders",
               order.(%{"tax_year" => 99_999_999_999})
             )

    # A control character PostgreSQL stores passes the lookup harmlessly; the
    # probe's own error answers.
    assert {:answered, 422, %{"errors" => %{"holder" => _}}} =
             outcome(:post, "/api/v1/tax/statement_snapshots", snapshot("Guest\u0007"))

    # An out-of-range year inside int4 is looked up harmlessly, then refused.
    assert {:answered, 422, %{"errors" => %{"tax_year" => _}}} =
             outcome(:put, "/api/v1/tax/parameters", %{
               "parameters" => Map.put(@parameters, "tax_year", 3000)
             })

    # A plain holder is recorded.
    assert {:answered, 201, %{"data" => %{"holder" => "Guest"}}} =
             outcome(:post, "/api/v1/tax/statement_snapshots", snapshot("Guest"))
  end
end
