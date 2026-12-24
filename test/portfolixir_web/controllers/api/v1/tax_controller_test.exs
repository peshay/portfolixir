defmodule PortfolixirWeb.Api.V1.TaxControllerTest do
  use PortfolixirWeb.ConnCase, async: false

  alias Portfolixir.Actor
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

  defp api_conn(conn) do
    conn
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
  end

  defp get_json(conn, path), do: conn |> api_conn() |> get(path)
  defp post_json(conn, path, body), do: conn |> api_conn() |> post(path, Jason.encode!(body))
  defp put_json(conn, path, body), do: conn |> api_conn() |> put(path, Jason.encode!(body))
  defp patch_json(conn, path, body), do: conn |> api_conn() |> patch(path, Jason.encode!(body))
  defp delete_json(conn, path), do: conn |> api_conn() |> delete(path)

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

  test "the seeded statutory parameters are readable, with rates as strings", %{conn: conn} do
    body = get_json(conn, "/api/v1/tax/parameters?jurisdiction=DE") |> json_response(200)

    year_2023 = Enum.find(body["data"], &(&1["tax_year"] == 2023))
    assert year_2023["saver_allowance_single"] == "1000"
    assert year_2023["capital_gains_tax_rate"] == "0.25"
    assert year_2023["built_in"] == true

    year_2022 = Enum.find(body["data"], &(&1["tax_year"] == 2022))
    assert year_2022["saver_allowance_single"] == "801"
  end

  test "parameters can be upserted", %{conn: conn} do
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

    body = conn |> put_json("/api/v1/tax/parameters", params) |> json_response(200)
    assert body["data"]["saver_allowance_single"] == "1100"
    assert body["data"]["built_in"] == false
  end

  test "an invalid rate is a 422 naming the field", %{conn: conn} do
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

    body = conn |> put_json("/api/v1/tax/parameters", params) |> json_response(422)
    assert body["errors"]["capital_gains_tax_rate"]
  end

  # User story (#889, G16 and G17):
  # As the operator's agent transcribing a tax statement,
  # I want an amount larger than its column holds refused on each write,
  # so that a typo answers with its field instead of a server error.
  test "an amount past its column answers 422 on its field and stores nothing", %{conn: conn} do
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
      answer = conn |> api_conn() |> dispatch(@endpoint, method, path, Jason.encode!(body))
      assert {path, answer.status} == {path, 422}
      assert Map.keys(json_response(answer, 422)["errors"]) == [field]
    end

    assert {Tax.list_snapshots(), Tax.list_allowance_orders()} == {[], []}
    refute Enum.any?(Tax.list_parameters(), &(&1.tax_year == 2031))
  end

  test "profiles reach create, list, update and delete parity", %{conn: conn} do
    created =
      conn
      |> post_json("/api/v1/tax/profiles", %{
        "profile" => %{"holder" => "Owner", "valid_from" => "2024-01-01"}
      })
      |> json_response(201)

    assert created["data"]["church_tax_liable"] == false
    assert created["data"]["church_tax_rate"] == "0"
    id = created["data"]["id"]

    listed = get_json(conn, "/api/v1/tax/profiles?holder=Owner") |> json_response(200)
    assert Enum.map(listed["data"], & &1["id"]) == [id]

    updated =
      conn
      |> patch_json("/api/v1/tax/profiles/#{id}", %{
        "profile" => %{"church_tax_liable" => true, "church_tax_rate" => "0.09"}
      })
      |> json_response(200)

    assert updated["data"]["church_tax_rate"] == "0.09"

    assert conn |> delete_json("/api/v1/tax/profiles/#{id}") |> json_response(200)

    assert get_json(conn, "/api/v1/tax/profiles?holder=Owner") |> json_response(200) == %{
             "data" => []
           }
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
  test "a liable profile without a church-tax rate answers 422 on POST and PATCH", %{conn: conn} do
    path = "/api/v1/tax/profiles"
    liable = %{"holder" => "Owner", "valid_from" => "2024-01-01", "church_tax_liable" => true}

    refused = %{
      "errors" => %{
        "church_tax_rate" => ["must be greater than 0 when liable for church tax"]
      }
    }

    assert conn |> post_json(path, %{"profile" => liable}) |> json_response(422) == refused
    assert get_json(conn, path <> "?holder=Owner") |> json_response(200) == %{"data" => []}

    created =
      conn
      |> post_json(path, %{"profile" => %{"holder" => "Owner", "valid_from" => "2024-01-01"}})
      |> json_response(201)

    one = path <> "/#{created["data"]["id"]}"
    turned_on = %{"profile" => %{"church_tax_liable" => true}}

    assert conn |> patch_json(one, turned_on) |> json_response(422) == refused

    assert get_json(conn, path <> "?holder=Owner") |> json_response(200) == %{
             "data" => [created["data"]]
           }

    with_rate = put_in(turned_on, ["profile", "church_tax_rate"], "0.09")
    assert conn |> patch_json(one, with_rate) |> json_response(200)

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
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{"statement_snapshot" => statement})
      |> json_response(201)

    assert recorded["data"]["church_tax_rate"] == "0.09"
    assert recorded["data"]["expected_capital_gains_tax"] == "1000"
    assert recorded["data"]["findings"] == []
  end

  test "listing profiles without a holder is a 422, not an unscoped dump", %{conn: conn} do
    body = get_json(conn, "/api/v1/tax/profiles") |> json_response(422)
    assert body["errors"]["holder"]
  end

  test "allowance orders reach put, list and delete parity", %{conn: conn} do
    created =
      conn
      |> put_json("/api/v1/tax/allowance_orders", %{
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

    listed =
      conn
      |> get_json("/api/v1/tax/allowance_orders?holder=Owner&tax_year=2025")
      |> json_response(200)

    assert Enum.map(listed["data"], & &1["id"]) == [id]

    assert conn |> delete_json("/api/v1/tax/allowance_orders/#{id}") |> json_response(200)
    assert get_json(conn, "/api/v1/tax/allowance_orders") |> json_response(200) == %{"data" => []}
  end

  test "a snapshot round-trips with its derived figures and as-of basis", %{conn: conn} do
    created =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{"statement_snapshot" => snapshot_params()})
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
    assert get_json(conn, "/api/v1/tax/statement_snapshots/#{id}") |> json_response(200)

    updated =
      conn
      |> patch_json("/api/v1/tax/statement_snapshots/#{id}", %{
        "statement_snapshot" => %{"note" => "page 4"}
      })
      |> json_response(200)

    assert updated["data"]["note"] == "page 4"

    assert conn |> delete_json("/api/v1/tax/statement_snapshots/#{id}") |> json_response(200)
    assert get_json(conn, "/api/v1/tax/statement_snapshots/#{id}") |> json_response(404)
  end

  test "a mis-transcribed figure comes back as an advisory finding, not a rejection", %{
    conn: conn
  } do
    body =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{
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

  test "a magnitude violation is a 422 naming the convention", %{conn: conn} do
    body =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{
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
  test "an explicit church-tax rate of 0 is kept, and church tax withheld beside it is refused",
       %{conn: conn} do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    created =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params(%{"church_tax_rate" => "0"})
      })
      |> json_response(201)

    assert Decimal.equal?(Decimal.new(created["data"]["church_tax_rate"]), Decimal.new("0"))

    refused =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{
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
  test "a PATCH with an empty or blank church-tax rate keeps the frozen rate", %{conn: conn} do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    created =
      conn
      |> post_json("/api/v1/tax/statement_snapshots", %{
        "statement_snapshot" => snapshot_params(%{"church_tax_withheld" => "72.00"})
      })
      |> json_response(201)

    id = created["data"]["id"]
    assert Decimal.equal?(Decimal.new(created["data"]["church_tax_rate"]), Decimal.new("0.09"))

    for rate <- ["", " "] do
      kept =
        conn
        |> patch_json("/api/v1/tax/statement_snapshots/#{id}", %{
          "statement_snapshot" => %{"church_tax_rate" => rate}
        })
        |> json_response(200)

      assert Decimal.equal?(Decimal.new(kept["data"]["church_tax_rate"]), Decimal.new("0.09")),
             inspect(rate)
    end

    zeroed =
      conn
      |> patch_json("/api/v1/tax/statement_snapshots/#{id}", %{
        "statement_snapshot" => %{"church_tax_rate" => "0", "church_tax_withheld" => "0"}
      })
      |> json_response(200)

    assert Decimal.equal?(Decimal.new(zeroed["data"]["church_tax_rate"]), Decimal.new("0"))
  end

  # The budget's parts and its reason: both loss pots and the allowance that
  # is left (ADR-0031, amendment of 2026-12-24).
  test "the trim budget rolls up per holder and states its coverage and its basis", %{conn: conn} do
    {:ok, _} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        %{
          institution: "Bank A",
          holder: "Owner",
          tax_year: 2025,
          as_of: ~D[2025-12-31],
          allowance_granted: Decimal.new("1000.00"),
          allowance_used: Decimal.new("400.00"),
          loss_pot_equities: Decimal.new("2500.00"),
          loss_pot_other: Decimal.new("300.00")
        },
        today: ~D[2026-01-15]
      )

    {:ok, _} =
      Tax.put_allowance_order(Actor.owner_ui(), %{
        holder: "Owner",
        institution: "Bank B",
        tax_year: 2025,
        amount_granted: Decimal.new("500.00")
      })

    body =
      get_json(conn, "/api/v1/tax/trim_budget?holder=Owner&tax_year=2025") |> json_response(200)

    assert body["data"]["tax_free_trim_budget"] == "3400"
    assert body["data"]["loss_pot_equities"] == "2500"
    assert body["data"]["loss_pot_other"] == "300"
    assert body["data"]["allowance_remaining"] == "600"

    basis = body["data"]["computation_basis"]

    assert basis["tax_free_trim_budget"] =~
             "loss_pot_equities + loss_pot_other + allowance_remaining"

    assert basis["input_series"] =~ "the latest recorded statement of each institution"
    assert basis["window"] =~ "as_of"
    assert basis["gaps"] =~ "missing_institutions"
    assert basis["assumptions"] =~ "section 20(6) EStG"
    assert basis["assumptions"] =~ "not confirmed by a tax adviser"

    # The allowance totals the fill level is read from (issue 795): sums over
    # the latest statement per institution, like the remaining amount.
    assert body["data"]["allowance_granted"] == "1000"
    assert body["data"]["allowance_used"] == "400"
    assert body["data"]["as_of"] == "2025-12-31"
    assert body["data"]["institutions"] == ["Bank A"]
    assert body["data"]["complete"] == false
    assert body["data"]["missing_institutions"] == ["Bank B"]
  end

  test "the trim budget requires a holder and a tax year", %{conn: conn} do
    assert get_json(conn, "/api/v1/tax/trim_budget") |> json_response(422)
    assert get_json(conn, "/api/v1/tax/trim_budget?holder=Owner") |> json_response(422)
  end

  test "the tax routes require a bearer token" do
    assert build_conn() |> get("/api/v1/tax/parameters") |> json_response(401)
  end
end
