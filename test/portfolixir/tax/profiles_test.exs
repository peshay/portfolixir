defmodule Portfolixir.Tax.ProfilesTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax

  # User story (2026-07-25, ADR-0031, story 19.2):
  # As a local portfolio maintainer,
  # I want my own tax situation to be effective-dated data rather than a
  # constant,
  # so that a change in my situation does not rewrite what an already-recorded
  # statement reconstructs to.
  #
  # Acceptance criteria:
  # - AC-2: church-tax liability defaults to NOT liable, the rate is 0 in that
  #   case, and assessment_type selects single/joint.
  # - AC-3: the profile in force is the greatest valid_from <= date, never an
  #   exact match.
  # - AC-4: adding a newer profile leaves an earlier lookup unchanged.
  # - AC-6: every profile write is journaled.

  test "a profile defaults to not liable for church tax with a zero rate" do
    {:ok, profile} =
      Tax.create_profile(Actor.owner_ui(), %{holder: "Owner", valid_from: ~D[2020-01-01]})

    refute profile.church_tax_liable
    assert Decimal.equal?(profile.church_tax_rate, Decimal.new("0"))
    assert profile.assessment_type == "single"
    assert profile.jurisdiction == "DE"
  end

  test "a non-zero church-tax rate on a not-liable profile is rejected" do
    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{
               holder: "Owner",
               valid_from: ~D[2020-01-01],
               church_tax_liable: false,
               church_tax_rate: Decimal.new("0.09")
             })

    assert %{church_tax_rate: [_ | _]} = errors_on(changeset)
  end

  test "a liable profile keeps its rate and its assessment type" do
    {:ok, profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2021-06-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09"),
        assessment_type: "joint"
      })

    assert profile.church_tax_liable
    assert Decimal.equal?(profile.church_tax_rate, Decimal.new("0.09"))
    assert profile.assessment_type == "joint"
  end

  test "a church-tax rate outside the unit interval is rejected even when liable" do
    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{
               holder: "Owner",
               valid_from: ~D[2020-01-01],
               church_tax_liable: true,
               church_tax_rate: Decimal.new("9")
             })

    assert %{church_tax_rate: [_ | _]} = errors_on(changeset)
  end

  # User story:
  # As a local portfolio maintainer who pays church tax,
  # I want a profile that says so without the rate refused,
  # so that a correct statement of mine is not checked against a rate of 0.
  #
  # Acceptance criteria:
  # - Liable without a rate, or with one of 0 as stored (0.00004 rounds to
  #   0.0000), is refused on the rate alone and stores nothing.
  # - A correction that turns liability on, or takes the rate of a liable
  #   profile to 0, is refused the same way and leaves the row as it was.
  # - Leaving the church takes both fields, liability off and the rate 0.
  # - A profile stored as liable at 0 before this rule names its rate with its
  #   next correction, whatever else that one changes.
  test "a liable profile needs a church-tax rate above 0, on create and on a correction" do
    owner = Actor.owner_ui()
    liable = %{holder: "Owner", valid_from: ~D[2020-01-01], church_tax_liable: true}
    refused = %{church_tax_rate: ["must be greater than 0 when liable for church tax"]}

    for rate <- [%{}, %{church_tax_rate: "0"}, %{church_tax_rate: "0.00004"}] do
      result = Tax.create_profile(owner, Map.merge(liable, rate))
      assert {:error, changeset} = result, inspect(rate)
      assert errors_on(changeset) == refused, inspect(rate)
    end

    assert Tax.list_profiles("Owner") == []

    {:ok, plain} = Tax.create_profile(owner, %{holder: "Owner", valid_from: ~D[2020-01-01]})
    result = Tax.update_profile(owner, plain, %{church_tax_liable: true})
    assert {:error, changeset} = result
    assert errors_on(changeset) == refused
    assert [%{church_tax_liable: false}] = Tax.list_profiles("Owner")

    {:ok, at_nine} =
      Tax.update_profile(owner, plain, %{church_tax_liable: true, church_tax_rate: "0.09"})

    assert {:error, changeset} = Tax.update_profile(owner, at_nine, %{church_tax_rate: "0"})
    assert errors_on(changeset) == refused
    assert [%{church_tax_liable: true, church_tax_rate: rate}] = Tax.list_profiles("Owner")
    assert Decimal.equal?(rate, Decimal.new("0.09"))

    {:ok, left} =
      Tax.update_profile(owner, at_nine, %{church_tax_liable: false, church_tax_rate: "0"})

    refute left.church_tax_liable
    assert Decimal.equal?(left.church_tax_rate, Decimal.new("0"))

    {:ok, earlier} =
      Repo.transaction(fn ->
        Repo.query!("SELECT set_config('portfolixir.journal_actor', 'test', true)")

        Repo.insert!(%Tax.Profile{
          holder: "Guest",
          valid_from: ~D[2020-01-01],
          church_tax_liable: true
        })
      end)

    assert {:error, changeset} = Tax.update_profile(owner, earlier, %{note: "moved"})
    assert errors_on(changeset) == refused

    assert {:ok, %{note: "moved"}} =
             Tax.update_profile(owner, earlier, %{note: "moved", church_tax_rate: "0.09"})
  end

  # User story:
  # As the agent recording or correcting a tax profile,
  # I want a null, a blank or an unreadable value in a field the profile cannot be
  # without answered with an error on that field,
  # so that I correct my request instead of finding a default over the taxpayer's
  # stored rate.
  #
  # Acceptance criteria:
  # - A null, an empty string or one of spaces in the holder, the jurisdiction,
  #   the liability, the rate or the assessment type is refused on that field, on
  #   a new profile and on a correction, of a profile that is liable and of one
  #   that is not.
  # - A liability or a rate that could not be read is the only error: the other
  #   one is not judged against a value nobody sent.
  # - Nothing is stored, changed or journaled.
  # - Left out, a field takes its default on a new profile and is kept on a
  #   correction.
  test "a null, blank or unreadable field a profile needs is refused on that field alone" do
    owner = Actor.owner_ui()
    new = %{holder: "Guest", valid_from: ~D[2026-01-01]}
    {:ok, %{id: plain}} = Tax.create_profile(owner, %{new | valid_from: ~D[2020-01-01]})

    {:ok, %{id: liable}} =
      Tax.create_profile(owner, %{
        holder: "Guest",
        valid_from: ~D[2023-01-01],
        church_tax_liable: true,
        church_tax_rate: "0.08",
        assessment_type: "joint"
      })

    {:ok, plain} = Tax.fetch_profile(plain)
    {:ok, liable} = Tax.fetch_profile(liable)

    blank = ["can't be blank"]
    invalid = ["is invalid"]

    refused =
      for(
        {field, message} <- [
          holder: blank,
          jurisdiction: blank,
          church_tax_liable: blank,
          church_tax_rate: ["is required"],
          assessment_type: blank
        ],
        {shape, value} <- [null: nil, empty: "", spaces: "  "],
        do: {"#{field} #{shape}", %{field => value}, %{field => message}}
      ) ++
        [
          {"liability null beside a rate", %{church_tax_liable: nil, church_tax_rate: "0.09"},
           %{church_tax_liable: blank}},
          {"liability empty beside a rate", %{church_tax_liable: "", church_tax_rate: "0.09"},
           %{church_tax_liable: blank}},
          {"liability no boolean beside a rate",
           %{church_tax_liable: "maybe", church_tax_rate: "0.09"}, %{church_tax_liable: invalid}},
          {"rate null beside a liability", %{church_tax_liable: true, church_tax_rate: nil},
           %{church_tax_rate: ["is required"]}},
          {"rate no number beside a liability",
           %{church_tax_liable: true, church_tax_rate: "abc"}, %{church_tax_rate: invalid}},
          {"jurisdiction and liability null", %{jurisdiction: nil, church_tax_liable: nil},
           %{jurisdiction: blank, church_tax_liable: blank}}
        ]

    for {write, call} <- [
          {"a new profile", &Tax.create_profile(owner, Map.merge(new, &1))},
          {"a correction of a profile that is not liable", &Tax.update_profile(owner, plain, &1)},
          {"a correction of a liable profile", &Tax.update_profile(owner, liable, &1)}
        ] do
      assert {write, for({row, sent, _errors} <- refused, do: {row, refusal(call.(sent))})} ==
               {write, for({row, _sent, errors} <- refused, do: {row, errors})}
    end

    assert Tax.list_profiles("Guest") == [liable, plain]
    assert length(Journal.list_entries(resource_type: "tax_profile")) == 2

    {:ok, corrected} = Tax.update_profile(owner, liable, %{church_tax_rate: "0.09"})
    assert corrected.church_tax_liable
    assert Decimal.equal?(corrected.church_tax_rate, "0.09")
    assert corrected.assessment_type == "joint"
  end

  defp refusal({:error, changeset}), do: errors_on(changeset)
  defp refusal(written), do: written

  # Identity.normalize/1 passes non-strings through so the cast reports the type
  # error rather than the normaliser masking it.
  test "a non-string holder is a type error, not a normalised value" do
    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{holder: 42, valid_from: ~D[2020-01-01]})

    assert %{holder: [_ | _]} = errors_on(changeset)
  end

  test "an unknown assessment type is rejected" do
    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{
               holder: "Owner",
               valid_from: ~D[2021-06-01],
               assessment_type: "household"
             })

    assert %{assessment_type: [_ | _]} = errors_on(changeset)
  end

  # AC-3: nearest-earlier-or-equal, the repo's `at_or_before` idiom.
  test "the profile in force is the greatest valid_from at or before the date" do
    {:ok, first} =
      Tax.create_profile(Actor.owner_ui(), %{holder: "Owner", valid_from: ~D[2018-01-01]})

    {:ok, second} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2021-03-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.09")
      })

    {:ok, third} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-07-01],
        assessment_type: "joint"
      })

    assert Tax.profile_in_force("Owner", ~D[2017-12-31]) == nil
    assert Tax.profile_in_force("Owner", ~D[2018-01-01]).id == first.id
    assert Tax.profile_in_force("Owner", ~D[2020-12-31]).id == first.id
    assert Tax.profile_in_force("Owner", ~D[2021-03-01]).id == second.id
    assert Tax.profile_in_force("Owner", ~D[2023-05-05]).id == second.id
    assert Tax.profile_in_force("Owner", ~D[2099-01-01]).id == third.id

    assert Tax.profile_in_force("Someone else", ~D[2023-05-05]) == nil
  end

  # AC-4: resolution is a pure function of (holder, on_date) — a later row does
  # not reach back in time.
  test "adding a newer profile leaves an earlier lookup unchanged" do
    {:ok, old} =
      Tax.create_profile(Actor.owner_ui(), %{holder: "Owner", valid_from: ~D[2019-01-01]})

    before = Tax.profile_in_force("Owner", ~D[2020-06-30])
    assert before.id == old.id

    {:ok, _newer} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2025-01-01],
        church_tax_liable: true,
        church_tax_rate: Decimal.new("0.08")
      })

    again = Tax.profile_in_force("Owner", ~D[2020-06-30])
    assert again.id == old.id
    refute again.church_tax_liable
    assert Decimal.equal?(again.church_tax_rate, Decimal.new("0"))
  end

  # §5a: one holder, however it was typed.
  test "the holder is normalised on write and matched case-insensitively" do
    {:ok, profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "  Owner   Name  ",
        valid_from: ~D[2020-01-01]
      })

    assert profile.holder == "Owner Name"
    assert Tax.profile_in_force("owner name", ~D[2021-01-01]).id == profile.id

    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{
               holder: "OWNER NAME",
               valid_from: ~D[2020-01-01]
             })

    assert %{holder: [_ | _]} = errors_on(changeset)
  end

  test "an empty holder is rejected" do
    assert {:error, changeset} =
             Tax.create_profile(Actor.owner_ui(), %{holder: "   ", valid_from: ~D[2020-01-01]})

    assert %{holder: [_ | _]} = errors_on(changeset)
  end

  test "profiles list newest first and update and delete are journaled" do
    {:ok, older} =
      Tax.create_profile(Actor.owner_ui(), %{holder: "Owner", valid_from: ~D[2019-01-01]})

    {:ok, newer} =
      Tax.create_profile(Actor.owner_ui(), %{holder: "Owner", valid_from: ~D[2023-01-01]})

    assert Enum.map(Tax.list_profiles("Owner"), & &1.id) == [newer.id, older.id]

    {:ok, updated} = Tax.update_profile(Actor.owner_ui(), newer, %{note: "moved"})
    assert updated.note == "moved"

    {:ok, _deleted} = Tax.delete_profile(Actor.owner_ui(), older)
    assert Enum.map(Tax.list_profiles("Owner"), & &1.id) == [newer.id]

    operations =
      Journal.list_entries(resource_type: "tax_profile")
      |> Enum.map(& &1.operation)
      |> Enum.sort()

    assert operations == [:create, :create, :delete, :update]
  end

  test "a write that bypasses the journal raises" do
    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(%Tax.Profile{holder: "Owner", valid_from: ~D[2020-01-01]})
    end
  end
end
