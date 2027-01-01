defmodule Portfolixir.Tax.ParametersTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax

  # User story (2026-07-25, ADR-0031, story 19.2):
  # As a local portfolio maintainer,
  # I want the statutory numbers to be year-scoped data rather than constants
  # in the code,
  # so that a statement from an earlier year still validates correctly.
  #
  # Acceptance criteria:
  # - AC-1: the consistency engine receives the year's rates and
  #   Sparer-Pauschbetrag ceilings as data (their figures: seed_test.exs).
  # - AC-6: every parameter write is journaled; a raw write raises.
  # - AC-7: the German history is seeded and survives the suite.
  # - AC-8: an unseeded year fails loudly, never falls back.

  test "the seeded history has every year from the Abgeltungsteuer to the current one" do
    years = Tax.list_parameters(jurisdiction: "DE") |> Enum.map(& &1.tax_year)
    assert years == Enum.to_list(2009..2026)
  end

  # AC-8: never guess a year whose law is not written.
  test "an unseeded year is an error, not the nearest year" do
    assert Tax.fetch_parameters("DE", 2027) == {:error, :not_found}
    assert Tax.fetch_parameters("DE", 2008) == {:error, :not_found}
  end

  # AC-6: arming is what makes the traceability guarantee real.
  test "writing a year's parameters again replaces its row, and both writes are journaled" do
    attrs = %{
      jurisdiction: "DE",
      tax_year: 2027,
      capital_gains_tax_rate: Decimal.new("0.25"),
      solidarity_surcharge_rate: Decimal.new("0.055"),
      saver_allowance_single: Decimal.new("1100.00"),
      saver_allowance_joint: Decimal.new("2200.00"),
      church_tax_rates: [Decimal.new("0.08"), Decimal.new("0.09")]
    }

    {:ok, created} = Tax.upsert_parameters(Actor.owner_ui(), attrs)
    refute created.built_in

    {:ok, updated} =
      Tax.upsert_parameters(
        Actor.owner_ui(),
        %{
          attrs
          | saver_allowance_single: Decimal.new("1200.00"),
            solidarity_surcharge_rate: Decimal.new("0")
        }
      )

    assert updated.id == created.id

    # A rate of zero is a law too: a Soli that is no longer levied.
    assert {digits(updated.saver_allowance_single), digits(updated.solidarity_surcharge_rate)} ==
             {"1200", "0"}

    entries =
      Journal.list_entries(resource_type: "tax_parameters", resource_id: to_string(created.id))

    assert entries |> Enum.map(& &1.operation) |> Enum.sort() == [:create, :update]
    assert Enum.all?(entries, &(&1.actor_type == :owner_ui))

    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(%Tax.Parameters{
        jurisdiction: "DE",
        tax_year: 2028,
        capital_gains_tax_rate: Decimal.new("0.25"),
        solidarity_surcharge_rate: Decimal.new("0.055"),
        saver_allowance_single: Decimal.new("1000.00"),
        saver_allowance_joint: Decimal.new("2000.00"),
        church_tax_rates: []
      })
    end
  end

  # User story:
  # As the operator or the agent writing a year's law,
  # I want a value that is no law refused on its field,
  # so that every statement of that year is not checked against it.
  #
  # Acceptance criteria:
  # - Each refusal names its field alone, and nothing is stored.
  # - A rate is a fraction from 0 to below 1: 0.25, not 25.
  # - A year or a jurisdiction no column can hold is refused before the year's
  #   row is looked up.
  test "refused parameters name their field and store nothing" do
    stored = Tax.list_parameters()
    out_of_range = ["must be less than or equal to 2200"]
    no_fraction = ["must be a fraction between 0 and 1 (0.25, not 25)"]
    capital_gains = %{capital_gains_tax_rate: no_fraction}
    solidarity = %{solidarity_surcharge_rate: no_fraction}

    refused = [
      {"the tax as a percentage", %{capital_gains_tax_rate: "25"}, capital_gains},
      {"the whole gain as the tax", %{capital_gains_tax_rate: "1"}, capital_gains},
      {"a tax below zero", %{capital_gains_tax_rate: "-0.25"}, capital_gains},
      {"the Soli as a percentage", %{solidarity_surcharge_rate: "5.5"}, solidarity},
      {"the whole tax as the Soli", %{solidarity_surcharge_rate: "1"}, solidarity},
      {"a Soli below zero", %{solidarity_surcharge_rate: "-0.055"}, solidarity},
      {"a church-tax rate as a percentage", %{church_tax_rates: ["0.08", "9"]},
       %{church_tax_rates: ["must all be fractions between 0 and 1 (0.09, not 9)"]}},
      {"a church-tax rate that rounds to the whole tax", %{church_tax_rates: ["0.99995"]},
       %{church_tax_rates: ["must all be fractions between 0 and 1 (0.09, not 9)"]}},
      {"more church-tax rates than there are states",
       %{church_tax_rates: List.duplicate("0.09", 17)},
       %{church_tax_rates: ["must hold at most 16 rates"]}},
      {"the year 3000", %{tax_year: 3000}, %{tax_year: out_of_range}},
      {"a year past int4", %{tax_year: 99_999_999_999}, %{tax_year: out_of_range}},
      {"a jurisdiction with a NUL", %{jurisdiction: "\u0000"}, %{jurisdiction: ["is invalid"]}}
    ]

    attrs = %{
      jurisdiction: "DE",
      tax_year: 2027,
      capital_gains_tax_rate: "0.25",
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1000.00",
      saver_allowance_joint: "2000.00"
    }

    for {row, sent, errors} <- refused do
      assert {:error, changeset} = Tax.upsert_parameters(Actor.owner_ui(), Map.merge(attrs, sent)),
             row

      assert {row, errors_on(changeset)} == {row, errors}
    end

    assert Tax.list_parameters() == stored
  end

  # User story (#1504, N-27):
  # As the operator whose agent writes a year's law,
  # I want the church's rates kept to the scale of the other rates,
  # so that one list cannot grow the row, and its journal images, without end.
  #
  # Acceptance criteria:
  # - Each rate of the list is stored as the same text sent as the year's tax
  #   rate is: rounded half up to four decimal places.
  # - A rate of many decimal places takes no more room in the row or in its
  #   journal entry than any other. Sixteen rates, one per state, are stored.
  test "the church's rates are stored at the scale of the other rates" do
    sent = ["0.08", "0.09005", "0.090049", "1E-6000"]
    rates = sent ++ List.duplicate("0.09", 12)

    attrs = %{
      jurisdiction: "DE",
      tax_year: 2027,
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1000.00",
      saver_allowance_joint: "2000.00"
    }

    for {rate, index} <- Enum.with_index(sent) do
      written = Map.merge(attrs, %{capital_gains_tax_rate: rate, church_tax_rates: rates})
      assert {:ok, _written} = Tax.upsert_parameters(Actor.owner_ui(), written)
      assert {:ok, stored} = Tax.fetch_parameters("DE", 2027)

      assert length(stored.church_tax_rates) == 16
      kept = Enum.at(stored.church_tax_rates, index)
      assert {rate, digits(kept)} == {rate, digits(stored.capital_gains_tax_rate)}
    end

    for entry <- Journal.list_entries(resource_type: "tax_parameters"),
        rate <- entry.after["church_tax_rates"] do
      assert String.length(rate) <= String.length("0.0000"), rate
    end
  end
end
