defmodule Portfolixir.Tax.StatementSnapshotsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax
  alias Portfolixir.Tax.StatementSnapshot

  @identity [:institution, :holder, :tax_year, :as_of]

  # User story (2026-07-25, ADR-0031, story 19.3):
  # As a local portfolio maintainer,
  # I want to record the tax block of a broker statement with its as-of date,
  # so that the loss pots and the remaining allowance are auditable local data
  # instead of a PDF I have to find again.
  #
  # Acceptance criteria:
  # - The row stores Decimal values, non-negative magnitudes, and is unique on
  #   (institution, holder, tax_year, as_of).
  # - The write is journaled with the acting actor; an unjournaled write fails
  #   loudly.
  # - A negative input and an as_of in the future are rejected with a message
  #   naming the convention — never silently normalised.
  # - The church-tax rate is resolved from the profile in force at as_of and
  #   frozen on the row, so a later profile edit never rewrites a recorded
  #   transcription.

  defp statement_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        institution: "Example Bank",
        holder: "Owner",
        tax_year: 2025,
        as_of: ~D[2025-12-31],
        taxable_income: Decimal.new("4200.00"),
        allowance_granted: Decimal.new("1000.00"),
        allowance_used: Decimal.new("1000.00"),
        loss_pot_equities: Decimal.new("2500.00"),
        loss_pot_other: Decimal.new("300.00"),
        loss_carryforward_prior_years: Decimal.new("0"),
        withholding_tax_pot: Decimal.new("45.00"),
        withholding_tax_credited: Decimal.new("12.00"),
        capital_gains_tax_withheld: Decimal.new("800.00"),
        solidarity_surcharge_withheld: Decimal.new("44.00"),
        church_tax_withheld: Decimal.new("0")
      },
      overrides
    )
  end

  # A statement recorded, and one corrected, on 15 January 2026.
  defp record(attrs), do: Tax.create_snapshot(Actor.owner_ui(), attrs, today: ~D[2026-01-15])

  defp correct(snapshot, attrs),
    do: Tax.update_snapshot(Actor.owner_ui(), snapshot, attrs, today: ~D[2026-01-15])

  defp refusal({:error, changeset}), do: errors_on(changeset)
  defp refusal(written), do: written

  test "records a tax-statement snapshot with exact Decimal magnitudes" do
    {:ok, snapshot} =
      Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    assert snapshot.institution == "Example Bank"
    assert snapshot.holder == "Owner"
    assert snapshot.tax_year == 2025
    assert snapshot.as_of == ~D[2025-12-31]
    assert snapshot.source == "manual"

    assert Decimal.equal?(snapshot.taxable_income, Decimal.new("4200.00"))
    assert Decimal.equal?(snapshot.loss_pot_equities, Decimal.new("2500.00"))
    assert Decimal.equal?(snapshot.capital_gains_tax_withheld, Decimal.new("800.00"))
    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0"))

    assert Enum.map(Tax.list_snapshots(), & &1.id) == [snapshot.id]
    assert Enum.map(Tax.list_snapshots(holder: "owner", tax_year: 2025), & &1.id) == [snapshot.id]
    assert Tax.list_snapshots(tax_year: 2024) == []
  end

  # User story:
  # As the operator or the agent transcribing a statement,
  # I want a figure the paper cannot carry refused with the rule it breaks,
  # so that no contradiction is stored and no sign is dropped in silence.
  #
  # Acceptance criteria:
  # - Each refusal names its field alone, in the words of the rule; nothing is
  #   stored.
  # - A printed church-tax rate of 0 is read as printed, whatever the profile
  #   says.
  # - A holder no column can hold is refused before the profile in force is
  #   looked up for it: the statement names no rate.
  test "a refused statement names its field and the rule, and stores nothing" do
    liable_profile("0.09")
    control = ["must not contain control characters or line breaks"]

    refused = [
      {"a negative amount", %{loss_pot_equities: "-2500.00"},
       %{
         loss_pot_equities: [
           "is recorded as a positive magnitude — enter the amount without its sign"
         ]
       }},
      {"more allowance used than granted", %{allowance_used: "1000.01"},
       %{allowance_used: ["must not exceed the granted allowance"]}},
      {"church tax withheld at a printed rate of 0",
       %{church_tax_rate: "0", church_tax_withheld: "72.00"},
       %{church_tax_withheld: ["must be 0 when the church-tax rate is 0"]}},
      {"a date after today", %{as_of: ~D[2026-01-16]}, %{as_of: ["must not lie in the future"]}},
      {"a holder with a NUL", %{holder: "Owner\u0000"}, %{holder: control}},
      {"a holder with a bell", %{holder: "Owner\a"}, %{holder: control}}
    ]

    assert for({row, sent, _errors} <- refused, do: {row, refusal(record(statement_attrs(sent)))}) ==
             for({row, _sent, errors} <- refused, do: {row, errors})

    assert Tax.list_snapshots() == []
  end

  # User story:
  # As the agent transcribing a statement that leaves a figure out,
  # I want a null or a blank for an amount answered with an error on it,
  # so that I leave the key out instead of finding a 0 over the recorded figure.
  #
  # Acceptance criteria:
  # - A null, an empty string or one of spaces in the holder, the institution or
  #   any of the eleven amounts is refused on that field, on a new statement and
  #   on a correction, alone and all at once.
  # - An amount or a rate that could not be read is the only error: the figure
  #   beside it is not judged against a value nobody sent.
  # - Nothing is stored, changed or journaled.
  # - Left out, an amount is 0 on a new statement and kept on a correction.
  test "a null or blank field a statement needs is refused on that field alone" do
    amounts = StatementSnapshot.money_fields()
    assert length(amounts) == 11

    {:ok, %{id: id}} =
      record(
        statement_attrs(%{
          allowance_used: "400.00",
          church_tax_rate: "0.09",
          church_tax_withheld: "72.00"
        })
      )

    {:ok, stored} = Tax.fetch_snapshot(id)
    new = Map.take(statement_attrs(%{institution: "Second Bank"}), @identity)

    blank = ["can't be blank"]
    invalid = ["is invalid"]

    refused =
      for(
        field <- [:holder, :institution | amounts],
        {shape, value} <- [null: nil, empty: "", spaces: "  "],
        do: {"#{field} #{shape}", %{field => value}, %{field => blank}}
      ) ++
        [
          {"every amount null", Map.new(amounts, &{&1, nil}), Map.new(amounts, &{&1, blank})},
          {"every amount empty", Map.new(amounts, &{&1, ""}), Map.new(amounts, &{&1, blank})},
          {"allowance_granted null beside an allowance used",
           %{allowance_granted: nil, allowance_used: "400"}, %{allowance_granted: blank}},
          {"allowance_granted empty beside an allowance used",
           %{allowance_granted: "", allowance_used: "400"}, %{allowance_granted: blank}},
          {"allowance_granted no number beside an allowance used",
           %{allowance_granted: "n/a", allowance_used: "1400"}, %{allowance_granted: invalid}},
          {"church_tax_withheld null at rate 0",
           %{church_tax_withheld: nil, church_tax_rate: "0"}, %{church_tax_withheld: blank}},
          {"church_tax_rate no number beside church tax withheld",
           %{church_tax_rate: "n/a", church_tax_withheld: "72"}, %{church_tax_rate: invalid}}
        ]

    for {write, call} <- [
          {"a new statement", &record(Map.merge(new, &1))},
          {"a correction", &correct(stored, &1)}
        ] do
      assert {write, for({row, sent, _errors} <- refused, do: {row, refusal(call.(sent))})} ==
               {write, for({row, _sent, errors} <- refused, do: {row, errors})}
    end

    assert Tax.list_snapshots() == [stored]
    assert [%{operation: :create}] = Journal.list_entries(resource_type: "tax_statement_snapshot")

    {:ok, created} = record(new)

    assert for(field <- amounts, do: digits(Map.fetch!(created, field))) ==
             List.duplicate("0", 11)

    {:ok, corrected} = correct(stored, %{allowance_used: "500"})

    assert {digits(corrected.allowance_granted), digits(corrected.allowance_used)} ==
             {"1000", "500"}
  end

  # E25 S6, F20: provenance is the system's to state. The public changeset
  # never casts a source, so neither an unknown value nor the reserved
  # `pdf_import` reaches the row; the database CHECK stays the backstop.
  test "a source in the attributes is never stored" do
    for source <- ["guesswork", "pdf_import"] do
      assert {:ok, snapshot} =
               Tax.create_snapshot(
                 Actor.owner_ui(),
                 statement_attrs(%{source: source, institution: "Example Bank #{source}"}),
                 today: ~D[2026-01-15]
               )

      assert snapshot.source == "manual"

      assert {:ok, %{source: "manual", note: "re-typed"}} =
               Tax.update_snapshot(
                 Actor.owner_ui(),
                 snapshot,
                 %{source: source, note: "re-typed"},
                 today: ~D[2026-01-15]
               )
    end
  end

  # Re-recording the same statement is a conflict, not a silent duplicate.
  test "the same statement recorded twice is a conflict" do
    {:ok, _first} =
      Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    assert {:error, changeset} =
             Tax.create_snapshot(
               Actor.owner_ui(),
               statement_attrs(%{institution: "EXAMPLE BANK"}),
               today: ~D[2026-01-15]
             )

    assert %{institution: [_ | _]} = errors_on(changeset)
  end

  test "a different as-of for the same year is a second snapshot" do
    {:ok, first} = Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    {:ok, second} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        statement_attrs(%{as_of: ~D[2025-06-30]}),
        today: ~D[2026-01-15]
      )

    # Newest as-of first: the trim budget is read off the latest statement.
    assert Enum.map(Tax.list_snapshots(), & &1.id) == [first.id, second.id]
    assert Tax.latest_snapshot("Example Bank", "Owner", 2025).id == first.id
  end

  # AC-4 of story 19.2, realised here: the resolved rate is frozen on the row.
  test "the church-tax rate is resolved from the profile in force and frozen" do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    {:ok, snapshot} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        statement_attrs(%{church_tax_withheld: Decimal.new("72.00")}),
        today: ~D[2026-01-15]
      )

    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.09"))

    {:ok, _later_profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2026-01-01],
        church_tax_liable: false
      })

    {:ok, reloaded} = Tax.fetch_snapshot(snapshot.id)
    assert Decimal.equal?(reloaded.church_tax_rate, Decimal.new("0.09"))
  end

  test "an explicit church-tax rate overrides the profile prefill" do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    {:ok, snapshot} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        statement_attrs(%{church_tax_rate: Decimal.new("0.08")}),
        today: ~D[2026-01-15]
      )

    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.08"))
  end

  # S33 L3 (#1492, N-04): "supplied" is read from the caller's attributes,
  # not from the changeset's changes, where a sent 0 equals the column's
  # default and vanished.
  defp liable_profile(rate) do
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new(rate)
      })
  end

  # User story (S33 L3, #1492): As the operator or the agent recording a
  # statement that prints a church-tax rate of 0, I want that 0 stored, so
  # that the row says what the statement says and not my profile's rate.
  # Acceptance criteria:
  # - An explicit rate of 0, in atom or string keys and as 0 or "0.00",
  #   is stored as 0 and journaled as 0, against a liable profile at 0.09.
  test "an explicit church-tax rate of 0 is kept against a liable profile, and journaled as sent" do
    liable_profile("0.09")

    {:ok, snapshot} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        statement_attrs(%{church_tax_rate: Decimal.new("0")}),
        today: ~D[2026-01-15]
      )

    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0"))
    {:ok, stored} = Tax.fetch_snapshot(snapshot.id)
    assert Decimal.equal?(stored.church_tax_rate, Decimal.new("0"))

    [entry] =
      Journal.list_entries(resource_type: "tax_statement_snapshot", operation: :create)

    assert Decimal.equal?(Decimal.new(entry.after["church_tax_rate"]), Decimal.new("0"))

    string_keyed =
      statement_attrs(%{institution: "Second Bank"})
      |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
      |> Map.put("church_tax_rate", "0.00")

    {:ok, second} = Tax.create_snapshot(Actor.owner_ui(), string_keyed, today: ~D[2026-01-15])
    assert Decimal.equal?(second.church_tax_rate, Decimal.new("0"))
  end

  # User story (S33 L3, #1492): As the operator, I want a statement that
  # names no rate to keep taking my profile's rate.
  # Acceptance criteria:
  # - An absent key, nil and an empty string each take the profile's 0.09.
  test "an absent, nil or empty church-tax rate still takes the profile's rate" do
    liable_profile("0.09")

    for {institution, rate_attrs} <- [
          {"Bank A", %{}},
          {"Bank B", %{church_tax_rate: nil}},
          {"Bank C", %{church_tax_rate: ""}}
        ] do
      {:ok, snapshot} =
        Tax.create_snapshot(
          Actor.owner_ui(),
          statement_attrs(Map.put(rate_attrs, :institution, institution)),
          today: ~D[2026-01-15]
        )

      assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.09")), institution
    end
  end

  # User story (S33 closing act, #1492): As the operator or the agent
  # recording a statement whose rate cell is blank, I want a rate of spaces
  # or a tab read as no rate, as an empty one is, so that my profile's rate
  # is stored and the church tax withheld beside it is not refused.
  # Acceptance criteria:
  # - A rate of " ", "  ", "\t" or "\n" (blank to the cast, which trims
  #   first) takes the liable profile's 0.09, exactly as "" does, and with
  #   72.00 church tax withheld the write succeeds.
  test "a blank church-tax rate takes the profile's rate, as an empty one does" do
    liable_profile("0.09")

    for {rate, index} <- Enum.with_index([" ", "  ", "\t", "\n"]) do
      {:ok, snapshot} =
        Tax.create_snapshot(
          Actor.owner_ui(),
          statement_attrs(%{
            institution: "Blank Bank #{index}",
            church_tax_rate: rate,
            church_tax_withheld: Decimal.new("72.00")
          }),
          today: ~D[2026-01-15]
        )

      assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.09")), inspect(rate)
      assert Decimal.equal?(snapshot.church_tax_withheld, Decimal.new("72.00")), inspect(rate)
    end
  end

  # User story (S33 L3, #1492): As the operator correcting a statement, I
  # want an update's rate of 0 stored, as it was before.
  # Acceptance criteria:
  # - An update that sends 0 over a row frozen at 0.09 stores 0; an update
  #   that sends no rate keeps the frozen 0.09.
  test "an update stores an explicit 0 and keeps the frozen rate when none is sent" do
    liable_profile("0.09")

    {:ok, snapshot} =
      Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.09"))

    {:ok, noted} =
      Tax.update_snapshot(Actor.owner_ui(), snapshot, %{note: "page 4"}, today: ~D[2026-01-15])

    assert Decimal.equal?(noted.church_tax_rate, Decimal.new("0.09"))

    {:ok, zeroed} =
      Tax.update_snapshot(Actor.owner_ui(), noted, %{"church_tax_rate" => "0"},
        today: ~D[2026-01-15]
      )

    assert Decimal.equal?(zeroed.church_tax_rate, Decimal.new("0"))
  end

  # User story (S33 closing act, #1492): As the operator or the agent
  # correcting a statement, I want an update that sends an empty or blank
  # rate to keep the frozen rate, so that a blank cell never zeroes it.
  # Acceptance criteria:
  # - Over a row frozen at 0.09, an update with church_tax_rate "", " " or
  #   nil keeps 0.09, and so does the stored row, where "" and " " stored 0;
  #   the create path is unchanged (the profile fill still applies).
  # - An update that sends "0" still stores 0.
  test "an update with an empty or blank church-tax rate keeps the frozen rate" do
    liable_profile("0.09")

    {:ok, snapshot} =
      Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    assert Decimal.equal?(snapshot.church_tax_rate, Decimal.new("0.09"))

    for rate <- ["", " ", nil] do
      {:ok, kept} =
        Tax.update_snapshot(
          Actor.owner_ui(),
          snapshot,
          %{"church_tax_rate" => rate, "note" => "page #{inspect(rate)}"},
          today: ~D[2026-01-15]
        )

      assert Decimal.equal?(kept.church_tax_rate, Decimal.new("0.09")), inspect(rate)
      {:ok, stored} = Tax.fetch_snapshot(snapshot.id)
      assert Decimal.equal?(stored.church_tax_rate, Decimal.new("0.09")), inspect(rate)
    end

    {:ok, zeroed} =
      Tax.update_snapshot(
        Actor.owner_ui(),
        snapshot,
        %{"church_tax_rate" => "0"},
        today: ~D[2026-01-15]
      )

    assert Decimal.equal?(zeroed.church_tax_rate, Decimal.new("0"))
  end

  test "updates and deletes are journaled, and an unknown id is not found" do
    {:ok, snapshot} =
      Tax.create_snapshot(Actor.owner_ui(), statement_attrs(), today: ~D[2026-01-15])

    {:ok, updated} =
      Tax.update_snapshot(
        Actor.owner_ui(),
        snapshot,
        %{note: "page 4 of the annual report"},
        today: ~D[2026-01-15]
      )

    assert updated.note == "page 4 of the annual report"

    {:ok, _deleted} = Tax.delete_snapshot(Actor.owner_ui(), snapshot.id)
    assert Tax.fetch_snapshot(snapshot.id) == {:error, :not_found}
    assert Tax.delete_snapshot(Actor.owner_ui(), snapshot.id) == {:error, :not_found}

    operations =
      Journal.list_entries(resource_type: "tax_statement_snapshot")
      |> Enum.map(& &1.operation)
      |> Enum.sort()

    assert operations == [:create, :delete, :update]
  end

  test "a write that bypasses the journal raises" do
    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(%Tax.StatementSnapshot{
        institution: "Example Bank",
        holder: "Owner",
        tax_year: 2025,
        as_of: ~D[2025-12-31],
        source: "manual"
      })
    end
  end
end
