defmodule Portfolixir.Tax.StatementSnapshotsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax
  alias Portfolixir.Tax.StatementSnapshot

  @identity [:institution, :holder, :tax_year, :as_of]

  # The bank is this file's own: a statement is one row per bank, taxpayer and
  # day, whoever's test writes it.
  @bank "Snapshot Bank"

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
  # - Where the row came from is the system's to state: a source in the
  #   attributes is not stored, neither on a new statement nor on a correction.
  # - The church-tax rate is resolved from the profile in force at as_of and
  #   frozen on the row, so a later profile edit never rewrites a recorded
  #   transcription.

  defp statement_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        institution: @bank,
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

  # The taxpayer liable for church tax at 9 % from mid-2023 on.
  defp liable_profile do
    {:ok, profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2023-07-01],
        church_tax_liable: true,
        church_tax_rate: "0.09"
      })

    profile
  end

  defp stored_rate(%{id: id}) do
    {:ok, stored} = Tax.fetch_snapshot(id)
    digits(stored.church_tax_rate)
  end

  test "a statement is stored with its exact figures, recorded by hand" do
    sent = statement_attrs(%{allowance_used: "900.05", loss_carryforward_prior_years: "150.00"})

    figures = fn row ->
      for(a <- StatementSnapshot.money_fields(), do: {a, Map.fetch!(row, a)})
    end

    {:ok, %{id: id}} = record(Map.put(sent, :source, "pdf_import"))
    {:ok, stored} = Tax.fetch_snapshot(id)

    assert Map.take(stored, @identity) == Map.take(sent, @identity)
    assert stored.source == "manual"
    assert digits(stored.church_tax_rate) == "0"

    for {{field, amount}, {field, written}} <- Enum.zip(figures.(stored), figures.(sent)) do
      assert_decimal(amount, written, field)
    end

    for source <- ["guesswork", "pdf_import"] do
      {:ok, corrected} = correct(stored, %{source: source, note: "not from #{source}"})
      assert {corrected.source, corrected.note} == {"manual", "not from #{source}"}
    end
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
    liable_profile()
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

  # Re-recording the same statement is a conflict, not a silent duplicate.
  test "a bank has one statement a day; the newest one leads" do
    {:ok, december} = record(statement_attrs())
    again = record(statement_attrs(%{institution: String.upcase(@bank)}))
    assert refusal(again) == %{institution: ["has already been taken"]}

    {:ok, june} = record(statement_attrs(%{as_of: ~D[2025-06-30]}))

    assert Enum.map(Tax.list_snapshots(), & &1.id) == [december.id, june.id]
    assert length(Tax.list_snapshots(holder: "owner", tax_year: 2025)) == 2
    assert Tax.list_snapshots(tax_year: 2024) == []
    # The trim budget is read off the latest statement.
    assert Tax.latest_snapshot(@bank, "Owner", 2025).id == december.id
  end

  # AC-4 of story 19.2, realised here: the resolved rate is frozen on the row.
  test "a statement takes the church-tax rate in force on its day and keeps it" do
    owner = Actor.owner_ui()
    profile = liable_profile()
    # In force on the day the statement is recorded, not on the statement's own.
    {:ok, _later} = Tax.create_profile(owner, %{holder: "Owner", valid_from: ~D[2026-01-01]})

    {:ok, december} = record(statement_attrs(%{church_tax_withheld: "72.00"}))
    assert stored_rate(december) == "0.09"

    {:ok, _corrected} = Tax.update_profile(owner, profile, %{church_tax_rate: "0.08"})

    {:ok, june} = record(statement_attrs(%{as_of: ~D[2025-06-30]}))
    assert {stored_rate(december), stored_rate(june)} == {"0.09", "0.08"}
  end

  # User story (S33 L3 and closing act, #1492):
  # As the operator or the agent recording a statement,
  # I want the church-tax rate it prints stored, a 0 as well, and my profile's
  # rate where it prints none,
  # so that the row says what the statement says and a blank cell never makes it
  # contradict the church tax withheld beside it.
  #
  # Acceptance criteria:
  # - Against a liable profile at 0.09 a sent 0.08 and a sent 0 are stored and
  #   journaled as sent, in atom and in string keys.
  # - An absent key, a null, an empty rate and one of spaces, a tab or a line
  #   break (blank to the cast, which trims first) take the profile's 0.09, and
  #   72.00 of church tax withheld beside it is no contradiction.
  test "a sent church-tax rate is stored, a blank one is the profile's" do
    liable_profile()

    rates = [
      {"0.08", %{church_tax_rate: "0.08"}, "0.08"},
      {"0", %{church_tax_rate: Decimal.new("0")}, "0"},
      {"0.00", %{church_tax_rate: "0.00"}, "0"},
      {"no key", %{}, "0.09"},
      {"null", %{church_tax_rate: nil}, "0.09"},
      {"empty", %{church_tax_rate: ""}, "0.09"},
      {"a space", %{church_tax_rate: " "}, "0.09"},
      {"two spaces", %{church_tax_rate: "  "}, "0.09"},
      {"a tab", %{church_tax_rate: "\t"}, "0.09"},
      {"a line break", %{church_tax_rate: "\n"}, "0.09"}
    ]

    for {keys, spelled} <- [
          {"atom keys", & &1},
          {"string keys", &Map.new(&1, fn {key, value} -> {Atom.to_string(key), value} end)}
        ] do
      stored =
        for {rate, sent, expected} <- rates do
          withheld = if expected == "0", do: "0", else: "72.00"

          attrs =
            %{institution: "#{@bank}, #{rate}, #{keys}", church_tax_withheld: withheld}
            |> statement_attrs()
            |> Map.merge(sent)

          {:ok, snapshot} = record(spelled.(attrs))

          assert [entry] =
                   Journal.list_entries(
                     resource_type: "tax_statement_snapshot",
                     resource_id: to_string(snapshot.id)
                   )

          {rate, stored_rate(snapshot), digits(Decimal.new(entry.after["church_tax_rate"]))}
        end

      assert {keys, stored} ==
               {keys, for({rate, _sent, expected} <- rates, do: {rate, expected, expected})}
    end
  end

  # User story (S33 L3 and closing act, #1492):
  # As the operator or the agent correcting a statement,
  # I want a sent rate stored, a 0 as well, and the frozen one kept where I send
  # none,
  # so that a blank cell never zeroes it.
  #
  # Acceptance criteria:
  # - Over a row frozen at 0.09 a correction that sends no rate, an empty, a
  #   blank or a null one keeps 0.09; one that sends 0 or 0.08 stores it.
  test "a correction stores a sent church-tax rate and keeps the frozen one when it is blank" do
    liable_profile()

    rates = [
      {"no key", %{}, "0.09"},
      {"empty", %{"church_tax_rate" => ""}, "0.09"},
      {"a space", %{"church_tax_rate" => " "}, "0.09"},
      {"null", %{"church_tax_rate" => nil}, "0.09"},
      {"0", %{"church_tax_rate" => "0"}, "0"},
      {"0.08", %{"church_tax_rate" => "0.08"}, "0.08"}
    ]

    stored =
      for {rate, sent, _expected} <- rates do
        {:ok, frozen} = record(statement_attrs(%{institution: "#{@bank}, #{rate}"}))
        {:ok, corrected} = correct(frozen, Map.put(sent, "note", "page 4"))
        {rate, corrected.note, stored_rate(corrected)}
      end

    assert stored == for({rate, _sent, expected} <- rates, do: {rate, "page 4", expected})
  end

  test "a correction and a deletion are journaled, and an unknown id is not found" do
    {:ok, snapshot} = record(statement_attrs())
    {:ok, updated} = correct(snapshot, %{note: "page 4 of the annual report"})
    assert updated.note == "page 4 of the annual report"

    {:ok, _deleted} = Tax.delete_snapshot(Actor.owner_ui(), snapshot.id)
    assert Tax.fetch_snapshot(snapshot.id) == {:error, :not_found}
    assert Tax.delete_snapshot(Actor.owner_ui(), snapshot.id) == {:error, :not_found}

    assert [resource_type: "tax_statement_snapshot"]
           |> Journal.list_entries()
           |> Enum.map(& &1.operation)
           |> Enum.sort() == [:create, :delete, :update]

    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(%StatementSnapshot{
        institution: @bank,
        holder: "Owner",
        tax_year: 2025,
        as_of: ~D[2025-12-31],
        source: "manual"
      })
    end
  end
end
