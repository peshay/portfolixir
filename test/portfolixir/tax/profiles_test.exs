defmodule Portfolixir.Tax.ProfilesTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax

  defp create(attrs), do: Tax.create_profile(Actor.owner_ui(), attrs)

  defp refusal({:error, changeset}), do: errors_on(changeset)
  defp refusal(written), do: written

  # A profile's church-tax liability and its rate.
  defp church_tax(profile), do: {profile.church_tax_liable, digits(profile.church_tax_rate)}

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
  test "a profile is single and not liable unless it says otherwise" do
    liable = %{church_tax_liable: true, church_tax_rate: "0.09", assessment_type: "joint"}

    for {holder, sent, stored} <- [
          {"Owner", %{}, {"DE", {false, "0"}, "single"}},
          {"Guest", liable, {"DE", {true, "0.09"}, "joint"}}
        ] do
      {:ok, _profile} = create(Map.merge(%{holder: holder, valid_from: ~D[2021-06-01]}, sent))
      assert [profile] = Tax.list_profiles(holder), holder

      assert {profile.jurisdiction, church_tax(profile), profile.assessment_type} == stored,
             holder
    end
  end

  # User story:
  # As a local portfolio maintainer who pays church tax,
  # I want a profile whose liability and rate do not fit refused on its field,
  # so that a correct statement of mine is not checked against a wrong rate.
  #
  # Acceptance criteria:
  # - Each refusal names its field alone, and nothing is stored.
  # - A rate is a fraction: 0.09, not 9. A profile that is not liable carries 0.
  # - A liable one carries a rate above 0 as stored: 0.00004 rounds to 0.0000.
  test "a refused profile names its field and stores nothing" do
    fraction = %{church_tax_rate: ["must be a fraction between 0 and 1 (0.09, not 9)"]}
    above_zero = %{church_tax_rate: ["must be greater than 0 when liable for church tax"]}

    refused = [
      {"not liable with a rate", %{church_tax_rate: "0.09"},
       %{church_tax_rate: ["must be 0 when not liable for church tax"]}},
      {"liable with a percentage", %{church_tax_liable: true, church_tax_rate: "9"}, fraction},
      {"liable with a rate of 1", %{church_tax_liable: true, church_tax_rate: "1"}, fraction},
      {"liable without a rate", %{church_tax_liable: true}, above_zero},
      {"liable at 0", %{church_tax_liable: true, church_tax_rate: "0"}, above_zero},
      {"liable at a rate that rounds to 0",
       %{church_tax_liable: true, church_tax_rate: "0.00004"}, above_zero},
      {"an unknown assessment type", %{assessment_type: "household"},
       %{assessment_type: ["is invalid"]}},
      # Identity.normalize/1 lets it through, so that the cast names the type.
      {"a holder that is no text", %{holder: 42}, %{holder: ["is invalid"]}}
    ]

    profile = %{holder: "Owner", valid_from: ~D[2020-01-01]}

    assert for(
             {row, sent, _errors} <- refused,
             do: {row, refusal(create(Map.merge(profile, sent)))}
           ) ==
             for({row, _sent, errors} <- refused, do: {row, errors})

    assert Tax.list_profiles("Owner") == []
  end

  # Acceptance criteria:
  # - A correction that turns liability on, or takes the rate of a liable
  #   profile to 0, is refused on the rate and leaves the row as it was.
  # - Leaving the church takes both fields, liability off and the rate 0.
  # - A profile stored as liable at 0 before this rule names its rate with its
  #   next correction, whatever else that one changes.
  test "a correction keeps liability and rate together" do
    owner = Actor.owner_ui()
    refused = %{church_tax_rate: ["must be greater than 0 when liable for church tax"]}
    stored = fn -> Enum.map(Tax.list_profiles("Owner"), &church_tax/1) end

    {:ok, profile} = create(%{holder: "Owner", valid_from: ~D[2020-01-01]})
    assert refusal(Tax.update_profile(owner, profile, %{church_tax_liable: true})) == refused
    assert stored.() == [{false, "0"}]

    {:ok, profile} =
      Tax.update_profile(owner, profile, %{church_tax_liable: true, church_tax_rate: "0.09"})

    assert refusal(Tax.update_profile(owner, profile, %{church_tax_rate: "0"})) == refused
    assert stored.() == [{true, "0.09"}]

    {:ok, _left} =
      Tax.update_profile(owner, profile, %{church_tax_liable: false, church_tax_rate: "0"})

    assert stored.() == [{false, "0"}]

    earlier =
      store_past_changeset!(%Tax.Profile{
        holder: "Guest",
        valid_from: ~D[2020-01-01],
        church_tax_liable: true
      })

    assert refusal(Tax.update_profile(owner, earlier, %{note: "moved"})) == refused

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

  # AC-3 and AC-4: nearest earlier or equal, the repo's `at_or_before` idiom; a
  # later profile does not reach back in time.
  test "the profile in force is the holder's latest one on or before the day" do
    for {valid_from, rest} <- [
          {~D[2024-07-01], %{assessment_type: "joint"}},
          {~D[2018-01-01], %{}},
          {~D[2021-03-01], %{church_tax_liable: true, church_tax_rate: "0.09"}}
        ] do
      {:ok, _profile} = create(Map.merge(%{holder: "Owner", valid_from: valid_from}, rest))
    end

    in_force = [
      {"Owner", ~D[2017-12-31], nil},
      {"Owner", ~D[2018-01-01], ~D[2018-01-01]},
      {"Owner", ~D[2021-02-28], ~D[2018-01-01]},
      {"Owner", ~D[2021-03-01], ~D[2021-03-01]},
      {"Owner", ~D[2024-06-30], ~D[2021-03-01]},
      {"Owner", ~D[2099-01-01], ~D[2024-07-01]},
      {"Someone else", ~D[2023-05-05], nil}
    ]

    for {holder, day, valid_from} <- in_force do
      profile = Tax.profile_in_force(holder, day)
      assert {holder, day, profile && profile.valid_from} == {holder, day, valid_from}
    end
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

  # AC-6: arming is what makes the traceability guarantee real.
  test "profiles list newest first, and every write is journaled" do
    {:ok, older} = create(%{holder: "Owner", valid_from: ~D[2019-01-01]})
    {:ok, newer} = create(%{holder: "Owner", valid_from: ~D[2023-01-01]})
    assert Enum.map(Tax.list_profiles("Owner"), & &1.id) == [newer.id, older.id]

    {:ok, updated} = Tax.update_profile(Actor.owner_ui(), newer, %{note: "moved"})
    {:ok, _deleted} = Tax.delete_profile(Actor.owner_ui(), older)
    assert [%{note: "moved"} = left] = Tax.list_profiles("Owner")
    assert left.id == updated.id

    assert [resource_type: "tax_profile"]
           |> Journal.list_entries()
           |> Enum.map(& &1.operation)
           |> Enum.sort() == [:create, :create, :delete, :update]

    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(%Tax.Profile{holder: "Owner", valid_from: ~D[2020-01-01]})
    end
  end
end
