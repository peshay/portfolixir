defmodule PortfolixirWeb.ApiV1QuoteBasisTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2, split!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 3]

  # User story (ADR-0028 §2, FR-13 self-describing responses, issue #590):
  # As an API/MCP consumer reading quote history after a split was booked,
  # I want each row to carry the stored close, the split-adjusted close and
  # the row's basis,
  # so that I can render a continuous series without re-deriving factors —
  # while the auditable stored values stay untouched.
  test "GET /api/v1/securities/:id/quotes serves stored close plus adjusted_close and basis" do
    world = base_world(name: "QB World", cash_name: "QB Cash", depot_name: "QB Depot")
    security = create_security!(name: "QB Co", ticker: "QBB")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quotes!(security, [{~D[2026-01-31], "110"}, {~D[2026-02-05], "12"}])
    split!(security, ~D[2026-02-02], {10, 1})

    assert [pre_split, post_split] = api_data("/api/v1/securities/#{security.id}/quotes")

    assert pre_split["date"] == "2026-01-31"
    assert pre_split["close"] == "110"
    assert pre_split["adjusted_close"] == "11"
    assert pre_split["basis"] == "raw"
    assert pre_split["adjusted"] == true

    assert post_split["date"] == "2026-02-05"
    assert post_split["close"] == "12"
    assert post_split["adjusted_close"] == "12"
    assert post_split["adjusted"] == false
  end

  # User story (ADR-0028 §2 misclassification guard over the API, issue #590):
  # As an MCP agent previewing a split booking,
  # I want the preview response to carry the stored closes around the
  # effective date and the basis check — with the escape-hatch flag named,
  # so that I can detect an already-adjusted history before booking.
  test "POST /api/v1/splits/preview exposes quotes_around and the quote_basis_check" do
    world = base_world(name: "QP World", cash_name: "QP Cash", depot_name: "QP Depot")
    security = create_security!(name: "QP Co", ticker: "QPP")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-05])
    # Continuous series classified raw: the guard must warn.
    put_quotes!(security, [{~D[2026-02-01], "10"}, {~D[2026-02-02], "10.2"}])

    %{"data" => data} =
      api_request(:post, "/api/v1/splits/preview", %{
        security_id: security.id,
        date: "2026-02-02",
        ratio_numerator: 10,
        ratio_denominator: 1
      })
      |> json_response(200)

    assert "quote_basis_contradiction" in data["warnings"]
    assert data["quote_basis_check"]["status"] == "contradiction"
    assert data["quote_basis_check"]["expected_basis"] == "raw"
    assert data["quote_basis_check"]["observed"] == "continuous"
    assert data["quote_basis_check"]["note"] =~ "treat_quotes_as_raw"

    assert [%{"date" => "2026-02-01", "close" => "10", "source" => "manual"}, _after] =
             data["quotes_around"]
  end
end
