defmodule PortfolixirWeb.ApiV1BoundedDatesTest do
  # E25 S4, F70 (#889): what a date may be is bounded_date_test.exs's subject,
  # that every changeset asks it bounded_date_sweep_test.exs's.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, book!: 3, buy!: 3, create_security!: 1, day: 1, policy_rule!: 3]

  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @range "must be a date between 1900-01-01 and 2999-12-31"

  # User story:
  # As the operator's agent writing a dated record over the API,
  # I want a date outside the accepted range, or after the day the record may
  # name, refused as a field error,
  # so that the date I sent is the one stored, and a slip of the year is never
  # kept.
  #
  # Acceptance criteria:
  # - Every writer of a date answers 422 naming the field and stores nothing
  #   for a date past the range, before it, given as parts or as a time.
  # - A note's as_of after today and an event's checked_at after tomorrow are
  #   refused, on a new event and an edited one.
  # - The same writes with a good date land, so the date alone was refused.
  test "a date outside the range is a 422 on its field, on every dated write, and nothing is stored" do
    world = base_world(name: "Bounded dates")
    security = create_security!(name: "Helios Solar Systems SE", ticker: nil)
    # ISINs of this case's own: one another test writes as well would make the
    # one wait for the other's end (#1018).
    renamed = create_security!(name: "Kestrel Industrial Group NV", isin: "NLEXMPL40011")
    buy!(world, security, date: ~D[2026-01-01])

    booked =
      book!(world, "deposit",
        cash_account_id: world.cash.id,
        date: ~D[2026-01-01],
        gross_amount: "100"
      )

    cap = %{
      "subject_type" => "security",
      "security_id" => security.id,
      "measure" => "weight",
      "kind" => "cap",
      "threshold" => "10",
      "severity" => "hard"
    }

    kept = policy_rule!(world, "Kept", cap)
    retired = policy_rule!(world, "Retired", cap)

    rules = "/api/v1/portfolios/#{world.portfolio.id}/policy_rules"
    notes = "/api/v1/securities/#{security.id}/notes"
    events = "/api/v1/securities/#{security.id}/events"

    evidence = %{
      "kind" => "evidence",
      "body" => "Order book grew.",
      "source_quality" => "primary",
      "as_of" => "2026-01-02"
    }

    thesis = Map.merge(evidence, %{"kind" => "thesis", "conviction" => "medium"})

    earnings = %{
      "kind" => "earnings",
      "date" => "2026-01-02",
      "timing" => "exact",
      "source_quality" => "primary"
    }

    window = %{earnings | "timing" => "window"}
    %{"data" => %{"id" => event}} = written!(:post, events, %{"event" => earnings})

    deposit = %{
      "portfolio_id" => world.portfolio.id,
      "cash_account_id" => world.cash.id,
      "type" => "deposit",
      "gross_amount" => "100",
      "currency_code" => "EUR"
    }

    statement = %{"institution" => "Example Bank", "holder" => "Owner", "tax_year" => 2026}
    split = %{"security_id" => security.id, "ratio_numerator" => 2, "ratio_denominator" => 1}

    # A date given as parts, in a year no date column holds as it is.
    parts = %{"year" => 6_000_000, "month" => 1, "day" => 1}
    time = "2026-01-01T00:00:00Z"
    before = "1899-12-31"
    past = "3000-01-01"
    in_range = "2026-01-02"
    today = iso(0)

    # The write and its body for a date; the date's field, a good date, a
    # refused one and what is said of it.
    writes = [
      {:post, rules,
       &%{"rule" => %{"name" => "Cap", "version" => Map.put(cap, "valid_from", &1)}},
       "valid_from", today, parts, @range},
      {:post, "/api/v1/policy_rules/#{kept.id}/versions",
       &%{"version" => Map.put(cap, "valid_from", &1)}, "valid_from", iso(1), parts, @range},
      {:post, "/api/v1/policy_rules/#{retired.id}/retire", &%{"valid_until" => &1}, "valid_until",
       today, past, @range},
      {:post, "/api/v1/transactions", &%{"transaction" => Map.put(deposit, "date", &1)}, "date",
       in_range, time, @range},
      {:patch, "/api/v1/transactions/#{booked.id}", &%{"transaction" => %{"date" => &1}}, "date",
       in_range, before, @range},
      {:post, "/api/v1/splits", &Map.put(split, "date", &1), "date", in_range, past, @range},
      {:put, "/api/v1/securities/#{security.id}/quotes",
       &%{"quotes" => [%{"date" => &1, "close" => "10", "source" => "manual"}]}, "date", in_range,
       before, @range},
      {:post, "/api/v1/securities/#{renamed.id}/isin-change",
       &%{"isin_change" => %{"new_isin" => "NLEXMPL40029", "changed_on" => &1}}, "changed_on",
       in_range, past, @range},
      {:post, "/api/v1/snapshots", &%{"name" => "Year end", "as_of" => &1}, "as_of", in_range,
       before, @range},
      {:post, "/api/v1/tax/statement_snapshots",
       &%{"statement_snapshot" => Map.put(statement, "as_of", &1)}, "as_of", in_range, before,
       @range},
      {:post, "/api/v1/tax/profiles", &%{"profile" => %{"holder" => "Owner", "valid_from" => &1}},
       "valid_from", in_range, past, @range},
      {:post, notes, &%{"note" => Map.put(evidence, "as_of", &1)}, "as_of", today, before,
       @range},
      {:post, notes, &%{"note" => Map.put(evidence, "as_of", &1)}, "as_of", today, iso(1),
       "must not be in the future"},
      {:post, notes, &%{"note" => Map.put(evidence, "valid_until", &1)}, "valid_until", in_range,
       past, @range},
      {:post, notes, &%{"note" => Map.put(thesis, "time_stop", &1)}, "time_stop", iso(30), past,
       @range},
      {:post, events, &%{"event" => Map.put(earnings, "date", &1)}, "date", in_range, past,
       @range},
      {:post, events, &%{"event" => Map.put(window, "date_end", &1)}, "date_end", "2026-01-05",
       past, @range},
      {:post, events, &%{"event" => Map.put(earnings, "checked_at", &1)}, "checked_at", iso(1),
       time, @range},
      {:post, events, &%{"event" => Map.put(earnings, "checked_at", &1)}, "checked_at", iso(1),
       iso(2), "must not be later than tomorrow"},
      {:patch, "/api/v1/security_events/#{event}", &%{"event" => %{"checked_at" => &1}},
       "checked_at", iso(1), iso(2), "must not be later than tomorrow"}
    ]

    stored = fingerprint()

    for {method, path, body, field, _good, refused, message} <- writes do
      errors = refused!(method, path, body.(refused))

      # A new rule names the errors of its version under it.
      assert {path, field, errors["version"] || errors} == {path, field, %{field => [message]}}
    end

    assert fingerprint() == stored

    for {method, path, body, _field, good, _refused, _message} <- writes,
        do: written!(method, path, body.(good))
  end

  # User story:
  # As the operator's agent booking on the first day a date may name,
  # I want the same date answered, stored and journaled,
  # so that no two reads of a booking disagree on its day.
  test "the stored row, the answer and the journal carry the same date" do
    world = base_world(name: "Edge date")
    edge = Date.to_iso8601(BoundedDate.earliest())

    %{"data" => booked} =
      written!(:post, "/api/v1/transactions", %{
        "transaction" => %{
          "portfolio_id" => world.portfolio.id,
          "cash_account_id" => world.cash.id,
          "type" => "deposit",
          "date" => edge,
          "gross_amount" => "100",
          "currency_code" => "EUR"
        }
      })

    [entry] = Journal.list_entries(resource_type: "transaction")
    stored = Repo.get!(Transaction, booked["id"]).date
    assert {booked["date"], Date.to_iso8601(stored), entry.after["date"]} == {edge, edge, edge}
  end

  defp iso(offset), do: offset |> day() |> Date.to_iso8601()

  defp refused!(method, path, body) do
    conn = api_request(method, path, body)
    assert conn.status == 422, "#{method} #{path} #{inspect(body)}: #{conn.status}"
    Jason.decode!(conn.resp_body)["errors"]
  end

  defp written!(method, path, body) do
    conn = api_request(method, path, body)
    assert conn.status in 200..204, "#{method} #{path}: #{conn.status} #{conn.resp_body}"
    if conn.resp_body != "", do: Jason.decode!(conn.resp_body)
  end
end
