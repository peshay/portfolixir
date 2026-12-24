defmodule PortfolixirWeb.Api.V1.TaxControllerTest do
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_errors: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax

  # User story (2026-07-25, ADR-0031, story 19.5):
  # As the operating LLM agent,
  # I want the recorded snapshots and the derived trim budget over the API,
  # so that I can size a trim without scraping PDFs.
  #
  # Acceptance criteria:
  # - Every financial decimal serialises as a string.
  # - The payload carries allowance_remaining, tax_free_trim_budget, the as_of
  #   basis and the consistency findings.
  # - Create/update/delete reach full parity for all four resources.
  # - Synthetic fixtures only; no network calls.

  defp snapshot_params(overrides \\ %{}) do
    Map.merge(
      %{
        "institution" => "Example Bank",
        "holder" => "Owner",
        "tax_year" => 2025,
        "as_of" => "2025-12-31",
        "taxable_income" => "12000.00",
        "allowance_granted" => "1000.00",
        "allowance_used" => "1000.00",
        "loss_pot_equities" => "2500.00",
        "capital_gains_tax_withheld" => "2550.00",
        "solidarity_surcharge_withheld" => "140.25",
        "withholding_tax_credited" => "200.00"
      },
      overrides
    )
  end

  test "the seeded statutory parameters are readable, with rates as strings" do
    parameters = api_data("/api/v1/tax/parameters?jurisdiction=DE")

    year_2023 = Enum.find(parameters, &(&1["tax_year"] == 2023))
    assert year_2023["saver_allowance_single"] == "1000"
    assert year_2023["capital_gains_tax_rate"] == "0.25"
    assert year_2023["built_in"] == true

    year_2022 = Enum.find(parameters, &(&1["tax_year"] == 2022))
    assert year_2022["saver_allowance_single"] == "801"
  end

  test "parameters can be upserted" do
    params = %{
      "parameters" => %{
        "jurisdiction" => "DE",
        "tax_year" => 2027,
        "capital_gains_tax_rate" => "0.25",
        "solidarity_surcharge_rate" => "0.055",
        "saver_allowance_single" => "1100.00",
        "saver_allowance_joint" => "2200.00"
      }
    }

    body = api_request(:put, "/api/v1/tax/parameters", params) |> json_response(200)
    assert body["data"]["saver_allowance_single"] == "1100"
    assert body["data"]["built_in"] == false
  end

  test "an invalid rate is a 422 naming the field" do
    params = %{
      "parameters" => %{
        "jurisdiction" => "DE",
        "tax_year" => 2027,
        "capital_gains_tax_rate" => "25",
        "solidarity_surcharge_rate" => "0.055",
        "saver_allowance_single" => "1100.00",
        "saver_allowance_joint" => "2200.00"
      }
    }

    body = api_request(:put, "/api/v1/tax/parameters", params) |> json_response(422)
    assert body["errors"]["capital_gains_tax_rate"]
  end

  # User story:
  # As the operator's agent transcribing a tax statement,
  # I want an amount larger than its column holds refused on each write,
  # so that a typo answers with its field instead of a server error.
  test "an amount past its column answers 422 on its field and stores nothing" do
    past = "100000000000000"
    order = %{"holder" => "Owner", "institution" => "Example Bank", "tax_year" => 2031}

    parameters = %{
      "jurisdiction" => "DE",
      "tax_year" => 2031,
      "capital_gains_tax_rate" => "0.25",
      "solidarity_surcharge_rate" => "0.055",
      "saver_allowance_single" => past,
      "saver_allowance_joint" => "2200.00"
    }

    for {method, path, body, field} <- [
          {:put, "/api/v1/tax/parameters", %{"parameters" => parameters},
           "saver_allowance_single"},
          {:put, "/api/v1/tax/allowance_orders",
           %{"allowance_order" => Map.put(order, "amount_granted", past)}, "amount_granted"},
          {:post, "/api/v1/tax/statement_snapshots",
           %{"statement_snapshot" => snapshot_params(%{"taxable_income" => past})},
           "taxable_income"}
        ] do
      answer = api_request(method, path, body)
      assert {path, answer.status} == {path, 422}
      assert Map.keys(json_response(answer, 422)["errors"]) == [field]
    end

    assert {Tax.list_snapshots(), Tax.list_allowance_orders()} == {[], []}
    refute Enum.any?(Tax.list_parameters(), &(&1.tax_year == 2031))
  end

  test "profiles reach create, list, update and delete parity" do
    created =
      api_request(:post, "/api/v1/tax/profiles", %{
        "profile" => %{"holder" => "Owner", "valid_from" => "2024-01-01"}
      })
      |> json_response(201)

    assert created["data"]["church_tax_liable"] == false
    assert created["data"]["church_tax_rate"] == "0"
    id = created["data"]["id"]

    assert Enum.map(api_data("/api/v1/tax/profiles?holder=Owner"), & &1["id"]) == [id]

    updated =
      api_request(:patch, "/api/v1/tax/profiles/#{id}", %{
        "profile" => %{"church_tax_liable" => true, "church_tax_rate" => "0.09"}
      })
      |> json_response(200)

    assert updated["data"]["church_tax_rate"] == "0.09"

    assert api_request(:delete, "/api/v1/tax/profiles/#{id}") |> json_response(200)

    assert api_data("/api/v1/tax/profiles?holder=Owner") == []
  end

  # User story:
  # As the operating LLM agent,
  # I want a taxpayer profile that is liable for church tax and names no rate
  # refused, so that I send the rate instead of storing one of 0.
  #
  # Acceptance criteria:
  # - POST with church_tax_liable true and no church_tax_rate answers 422
  #   naming church_tax_rate alone and stores no profile.
  # - PATCH that turns liability on without the rate answers the same and
  #   leaves the profile as it was.
  # - With the rate both are stored, and a correct statement at 9 % is taken
  #   with its church tax and shows no finding.
  test "a liable profile without a church-tax rate answers 422 on POST and PATCH" do
    path = "/api/v1/tax/profiles"
    liable = %{"holder" => "Owner", "valid_from" => "2024-01-01", "church_tax_liable" => true}

    refused = %{
      "errors" => %{
        "church_tax_rate" => ["must be greater than 0 when liable for church tax"]
      }
    }

    assert api_request(:post, path, %{"profile" => liable}) |> json_response(422) == refused
    assert api_data(path <> "?holder=Owner") == []

    created =
      api_request(:post, path, %{
        "profile" => %{"holder" => "Owner", "valid_from" => "2024-01-01"}
      })
      |> json_response(201)

    one = path <> "/#{created["data"]["id"]}"
    turned_on = %{"profile" => %{"church_tax_liable" => true}}

    assert api_request(:patch, one, turned_on) |> json_response(422) == refused

    assert api_data(path <> "?holder=Owner") == [created["data"]]

    with_rate = put_in(turned_on, ["profile", "church_tax_rate"], "0.09")
    assert api_request(:patch, one, with_rate) |> json_response(200)

    statement =
      snapshot_params(%{
        "taxable_income" => "4090.00",
        "allowance_used" => "0.00",
        "withholding_tax_credited" => "0.00",
        "capital_gains_tax_withheld" => "1000.00",
        "solidarity_surcharge_withheld" => "55.00",
        "church_tax_withheld" => "90.00"
      })

    recorded =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{"statement_snapshot" => statement})
      |> json_response(201)

    assert recorded["data"]["church_tax_rate"] == "0.09"
    assert recorded["data"]["expected_capital_gains_tax"] == "1000"
    assert recorded["data"]["findings"] == []
  end

  test "listing profiles without a holder is a 422, not an unscoped dump" do
    assert [_message] = api_errors("/api/v1/tax/profiles")["holder"]
  end

  test "allowance orders reach put, list and delete parity" do
    created =
      api_request(:put, "/api/v1/tax/allowance_orders", %{
        "allowance_order" => %{
          "holder" => "Owner",
          "institution" => "Example Bank",
          "tax_year" => 2025,
          "amount_granted" => "1000.00"
        }
      })
      |> json_response(200)

    assert created["data"]["amount_granted"] == "1000"
    id = created["data"]["id"]

    orders = api_data("/api/v1/tax/allowance_orders?holder=Owner&tax_year=2025")
    assert Enum.map(orders, & &1["id"]) == [id]

    assert api_request(:delete, "/api/v1/tax/allowance_orders/#{id}") |> json_response(200)
    assert api_data("/api/v1/tax/allowance_orders") == []
  end

  test "a snapshot round-trips with its derived figures and as-of basis" do
    created =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params()
      })
      |> json_response(201)

    data = created["data"]
    assert data["as_of"] == "2025-12-31"
    assert data["loss_pot_equities"] == "2500"
    assert data["allowance_remaining"] == "0"
    assert data["tax_free_trim_budget"] == "2500"
    assert data["expected_capital_gains_tax"] == "2550"
    assert data["findings"] == []
    assert is_boolean(data["stale"])

    # Every money value is a string, never a JSON number.
    for key <- ~w(taxable_income allowance_granted allowance_used loss_pot_equities
                  loss_pot_other loss_carryforward_prior_years withholding_tax_pot
                  withholding_tax_credited capital_gains_tax_withheld
                  solidarity_surcharge_withheld church_tax_withheld church_tax_rate) do
      assert is_binary(data[key]), "#{key} must serialize as a string"
    end

    id = data["id"]
    assert api_data("/api/v1/tax/statement_snapshots/#{id}")["id"] == id

    updated =
      api_request(:patch, "/api/v1/tax/statement_snapshots/#{id}", %{
        "statement_snapshot" => %{"note" => "page 4"}
      })
      |> json_response(200)

    assert updated["data"]["note"] == "page 4"

    assert api_request(:delete, "/api/v1/tax/statement_snapshots/#{id}") |> json_response(200)
    assert api_conn() |> get("/api/v1/tax/statement_snapshots/#{id}") |> json_response(404)
  end

  test "a mis-transcribed figure comes back as an advisory finding, not a rejection" do
    body =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" =>
          snapshot_params(%{
            "capital_gains_tax_withheld" => "5250.00",
            "solidarity_surcharge_withheld" => "288.75"
          })
      })
      |> json_response(201)

    assert [finding] = body["data"]["findings"]
    assert finding["code"] == "c3"
    assert finding["severity"] == "advisory"
    assert finding["recorded"] == "5250"
    assert finding["expected"] == "2550"
    assert finding["gap"] == "2700"
    refute Map.has_key?(finding, "correction")
  end

  test "a magnitude violation is a 422 naming the convention" do
    body =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params(%{"loss_pot_equities" => "-2500.00"})
      })
      |> json_response(422)

    assert [message] = body["errors"]["loss_pot_equities"]
    assert message =~ "magnitude"
  end

  # User story (S33 L3, #1492, N-04): As the agent recording a statement
  # that prints a church-tax rate of 0, I want the 0 I send stored, and a
  # withheld church tax beside it refused, whatever the holder's profile.
  # Acceptance criteria:
  # - Against a liable profile at 0.09, POST with church_tax_rate "0" answers
  #   201 with the rate 0, not 0.09.
  # - The same with church_tax_withheld "72.00" answers 422 on
  #   church_tax_withheld and stores nothing.
  test "an explicit church-tax rate of 0 is kept, and church tax withheld beside it is refused" do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    created =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params(%{"church_tax_rate" => "0"})
      })
      |> json_response(201)

    assert Decimal.equal?(Decimal.new(created["data"]["church_tax_rate"]), Decimal.new("0"))

    refused =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" =>
          snapshot_params(%{
            "institution" => "Second Bank",
            "church_tax_rate" => "0",
            "church_tax_withheld" => "72.00"
          })
      })
      |> json_response(422)

    assert refused["errors"] == %{
             "church_tax_withheld" => ["must be 0 when the church-tax rate is 0"]
           }

    assert Enum.map(Tax.list_snapshots(), & &1.institution) == ["Example Bank"]
  end

  # User story (S33 closing act, #1492): As the agent correcting a
  # statement over the API, I want a PATCH whose church_tax_rate is empty or
  # blank to keep the frozen rate, so that a blank field never zeroes it.
  # Acceptance criteria:
  # - Over a snapshot frozen at 0.09, PATCH with church_tax_rate "" or " "
  #   answers 200 with the rate 0.09; PATCH with "0" (and no church tax
  #   withheld) answers 200 with 0.
  test "a PATCH with an empty or blank church-tax rate keeps the frozen rate" do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    created =
      api_request(:post, "/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params(%{"church_tax_withheld" => "72.00"})
      })
      |> json_response(201)

    id = created["data"]["id"]
    assert Decimal.equal?(Decimal.new(created["data"]["church_tax_rate"]), Decimal.new("0.09"))

    for rate <- ["", " "] do
      kept =
        api_request(:patch, "/api/v1/tax/statement_snapshots/#{id}", %{
          "statement_snapshot" => %{"church_tax_rate" => rate}
        })
        |> json_response(200)

      assert Decimal.equal?(Decimal.new(kept["data"]["church_tax_rate"]), Decimal.new("0.09")),
             inspect(rate)
    end

    zeroed =
      api_request(:patch, "/api/v1/tax/statement_snapshots/#{id}", %{
        "statement_snapshot" => %{"church_tax_rate" => "0", "church_tax_withheld" => "0"}
      })
      |> json_response(200)

    assert Decimal.equal?(Decimal.new(zeroed["data"]["church_tax_rate"]), Decimal.new("0"))
  end

  # The budget's parts and its reason: both loss pots and the allowance that
  # is left (ADR-0031, amendment of 2026-12-24).
  test "the trim budget rolls up per holder and states its coverage and its basis" do
    statement!("Owner", "Bank A", ~D[2025-12-31], %{
      allowance_granted: "1000.00",
      allowance_used: "400.00",
      loss_pot_equities: "2500.00",
      loss_pot_other: "300.00"
    })

    allowance_order!("Owner", "Bank B", 2025, "500.00")

    budget = api_data("/api/v1/tax/trim_budget?holder=Owner&tax_year=2025")
    assert budget["tax_free_trim_budget"] == "3400"
    assert budget["loss_pot_equities"] == "2500"
    assert budget["loss_pot_other"] == "300"
    assert budget["allowance_remaining"] == "600"

    basis = budget["computation_basis"]

    assert basis["tax_free_trim_budget"] =~
             "loss_pot_equities + loss_pot_other + allowance_remaining"

    assert basis["input_series"] =~ "the latest recorded statement of each institution"
    assert basis["window"] =~ "as_of"
    assert basis["gaps"] =~ "missing_institutions"
    assert basis["assumptions"] =~ "section 20(6) EStG"
    assert basis["assumptions"] =~ "not confirmed by a tax adviser"

    # The allowance totals the fill level is read from (issue 795): sums over
    # the latest statement per institution, like the remaining amount.
    assert budget["allowance_granted"] == "1000"
    assert budget["allowance_used"] == "400"
    assert budget["as_of"] == "2025-12-31"
    assert budget["institutions"] == ["Bank A"]
    assert budget["complete"] == false
    assert budget["missing_institutions"] == ["Bank B"]
  end

  # User story:
  # As an agent reading the operator's tax records,
  # I want every statement, order and budget to name what a token wrote,
  # so that no token's figure is read as the operator's own transcription.
  #
  # Acceptance criteria:
  # - A token's correction of the operator's statement reads corrected_by agent
  #   beside the author operator, is journaled as the token's, and moves the
  #   trim budget.
  # - A statement and an order a token recorded read author agent and no
  #   corrector; the statement's source stays manual, the system's word for how
  #   the figures arrived.
  # - The trim budget lists the institutions resting on an agent's statement
  #   beside all it covers.
  test "the tax reads name what a token recorded and corrected" do
    statements = "/api/v1/tax/statement_snapshots"
    budget = "/api/v1/tax/trim_budget?holder=Owner&tax_year=2025"
    used_up = %{allowance_granted: "1000", allowance_used: "1000"}

    mine = statement!("Owner", "Quayside Bank", ~D[2025-12-31], used_up)
    statement!("Owner", "Quayside Trust", ~D[2025-12-31], %{})
    assert %{"tax_free_trim_budget" => "0", "agent_institutions" => []} = api_data(budget)

    correction = %{"statement_snapshot" => %{"loss_pot_equities" => "25000"}}
    api_request(:patch, "#{statements}/#{mine.id}", correction) |> json_response(200)

    assert %{"author" => "operator", "corrected_by" => "agent"} =
             api_data("#{statements}/#{mine.id}")

    assert [%{actor_type: :api_token_rw}] =
             Journal.list_entries(resource_type: "tax_statement_snapshot", operation: :update)

    assert %{"tax_free_trim_budget" => "25000", "agent_institutions" => ["Quayside Bank"]} =
             api_data(budget)

    new = snapshot_params(%{"institution" => "Quayside Savings"})

    posted =
      api_request(:post, statements, %{"statement_snapshot" => new}) |> json_response(201)

    assert %{"author" => "agent", "corrected_by" => nil, "source" => "manual"} =
             api_data("#{statements}/#{posted["data"]["id"]}")

    order = %{
      "holder" => "Owner",
      "institution" => "Quayside Bank",
      "tax_year" => 2025,
      "amount_granted" => "600"
    }

    api_request(:put, "/api/v1/tax/allowance_orders", %{"allowance_order" => order})
    |> json_response(200)

    assert [%{"author" => "agent", "corrected_by" => nil}] =
             api_data("/api/v1/tax/allowance_orders")

    assert %{
             "institutions" => ["Quayside Bank", "Quayside Savings", "Quayside Trust"],
             "agent_institutions" => ["Quayside Bank", "Quayside Savings"]
           } = api_data(budget)
  end

  test "the trim budget requires a holder and a tax year" do
    assert [_message] = api_errors("/api/v1/tax/trim_budget?tax_year=2025")["holder"]
    assert [_message] = api_errors("/api/v1/tax/trim_budget?holder=Owner")["tax_year"]
  end

  test "the tax routes require a bearer token" do
    assert build_conn() |> get("/api/v1/tax/parameters") |> json_response(401)
  end
end
