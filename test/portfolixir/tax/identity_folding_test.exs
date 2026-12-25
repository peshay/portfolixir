defmodule Portfolixir.Tax.IdentityFoldingTest do
  # A taxpayer and a bank are free text that three tables are keyed on (#891,
  # G21 and G22). What is stored is composed (NFC), without format characters
  # and with one plain space between words; what is the same name is the
  # database's to say, by the lower() of its unique indexes: Elixir's own fold
  # differs from it on the capital dotted I. The taxpayers are this file's own:
  # two async tests that store one identity wait for each other.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Tax
  alias Portfolixir.Tax.Identity

  # Each record that names a taxpayer, and a bank with it, written for them.
  defp write(:profile, holder, _bank),
    do: Tax.create_profile(Actor.owner_ui(), %{holder: holder, valid_from: ~D[2020-01-01]})

  defp write(:order, holder, bank) do
    Tax.put_allowance_order(Actor.owner_ui(), %{
      holder: holder,
      institution: bank,
      tax_year: 2025,
      amount_granted: "1000.00"
    })
  end

  defp write(:statement, holder, bank) do
    Tax.create_snapshot(Actor.owner_ui(), %{
      holder: holder,
      institution: bank,
      tax_year: 2025,
      as_of: ~D[2025-06-30]
    })
  end

  # Every read that takes a taxpayer or a bank, with the rows it answers.
  defp reads(:profile, holder, _bank) do
    [
      in_force: List.wrap(Tax.profile_in_force(holder, ~D[2025-06-30])),
      by_taxpayer: Tax.list_profiles(holder)
    ]
  end

  defp reads(:order, holder, bank) do
    [
      by_taxpayer: Tax.list_allowance_orders(holder: holder),
      by_bank: Tax.list_allowance_orders(institution: bank)
    ]
  end

  defp reads(:statement, holder, bank) do
    [
      latest: List.wrap(Tax.latest_snapshot(bank, holder, 2025)),
      by_taxpayer: Tax.list_snapshots(holder: holder),
      by_bank: Tax.list_snapshots(institution: bank)
    ]
  end

  defp names({:error, changeset}), do: errors_on(changeset)
  defp names({:ok, row}), do: names(row)
  defp names(%Tax.Profile{holder: holder}), do: {holder}
  defp names(%{holder: holder, institution: bank}), do: {holder, bank}

  # User story:
  # As the operator typing a taxpayer or a bank the way it comes out of a
  # statement — a non-breaking space, a decomposed umlaut, an invisible
  # character copied along —
  # I want it stored as the one spelling it reads as,
  # so that it matches the rows already recorded for that identity.
  #
  # Acceptance criteria:
  # - A name is composed to NFC, loses its format characters, and has one space
  #   for every run of Unicode spaces and none at its ends.
  # - A name of nothing but spaces and format characters is refused as blank on
  #   the profile, the allowance order and the statement.
  test "a name is stored as the one spelling it reads as, and an empty one is refused" do
    blank = " \u{200B}\u{00A0}\u{FEFF} "

    for {row, typed, stored} <- [
          {"a decomposed umlaut", "Mu\u{0308}ller", "Müller"},
          {"runs of plain spaces", "  Order   Bank  AG ", "Order Bank AG"},
          {"Unicode spaces", "Anna\u{00A0}\u{2007}\u{202F} Muster\u{3000}", "Anna Muster"},
          {"format characters", "Bank\u{200B} Eins\u{2060}\u{00AD}", "Bank Eins"},
          {"nothing else", blank, ""}
        ],
        do: assert({row, Identity.normalize(typed)} == {row, stored})

    for {row, written, field} <- [
          {"a profile's taxpayer", write(:profile, blank, nil), :holder},
          {"an order's taxpayer", write(:order, blank, "Bank Eins"), :holder},
          {"an order's bank", write(:order, "Clara Beispiel", blank), :institution},
          {"an order's bank of plain spaces", write(:order, "Clara Beispiel", "  "),
           :institution},
          {"a statement's taxpayer", write(:statement, blank, "Bank Eins"), :holder},
          {"a statement's bank", write(:statement, "Clara Beispiel", blank), :institution}
        ],
        do: assert({row, names(written)} == {row, %{field => ["can't be blank"]}})
  end

  # User story (ADR-0031 §5a, G21):
  # As the operator recording a taxpayer or a bank again in another case,
  # I want the row that is there meant,
  # so that no instruction is reported missing that I have given, and no
  # taxpayer of mine is two.
  #
  # Acceptance criteria:
  # - The names are stored in the case they were typed in.
  # - Written again in another case, an order replaces the one that is there and
  #   takes the new spelling; a profile of the same first day and a statement of
  #   the same day are refused as there already.
  # - Every read by a taxpayer or a bank finds the row under a third spelling.
  test "a name written in another case is the same taxpayer and the same bank" do
    taken = ["has already been taken"]

    for {record, stored, again} <- [
          {:profile, {"İrem Beispiel"}, %{holder: taken}},
          {:order, {"İrem Beispiel", "İstanbul Bank"}, {"İREM BEISPIEL", "İSTANBUL BANK"}},
          {:statement, {"İrem Beispiel", "İstanbul Bank"}, %{institution: taken}}
        ] do
      assert {:ok, %{id: id} = first} = write(record, " İrem   Beispiel ", "İstanbul\u{00A0}Bank")
      assert {record, names(first)} == {record, stored}
      assert {record, names(write(record, "İREM BEISPIEL", "İSTANBUL BANK"))} == {record, again}

      for {read, rows} <- reads(record, "irem beispiel", "istanbul bank"),
          do: assert({record, read, Enum.map(rows, & &1.id)} == {record, read, [id]})
    end
  end

  # Two taxpayers in five statements, no two of them spelled alike, and two
  # orders of the first: one for a bank that sent its statement under another
  # spelling, one for a bank that sent none.
  defp spelled_apart! do
    for {holder, bank, as_of, used} <- [
          {"Clara Beispiel", "İstanbul Bank", ~D[2025-06-30], "100"},
          {"CLARA\u{00A0}BEISPIEL", "ISTANBUL BANK", ~D[2025-09-30], "300"},
          {"clara beispiel", "Bank Zwei", ~D[2025-08-31], "100"},
          {"Mu\u{0308}ller", "Bank Eins", ~D[2025-08-31], "100"},
          {"müller", "BANK EINS", ~D[2025-09-30], "200"}
        ] do
      amounts = %{allowance_granted: "500", allowance_used: used, loss_pot_equities: "1000"}
      statement!(holder, bank, as_of, amounts)
    end

    allowance_order!("Clara Beispiel", "İstanbul Bank", 2025, "500")
    allowance_order!("Clara Beispiel", "Bank Drei", 2025, "500")
  end

  # User story (G22):
  # As the operator whose statements carry one taxpayer in several spellings,
  # I want one trim budget for that taxpayer,
  # so that it is neither split nor counted twice.
  #
  # Acceptance criteria:
  # - The statements of two taxpayers under five spellings list two, each in the
  #   spelling recorded last.
  # - A taxpayer's budget counts each bank once, from its latest statement: a
  #   later one under another spelling of the bank replaces the earlier one.
  # - An order counts as covered by a statement under another spelling of its
  #   bank; a bank without a statement stays missing.
  test "spellings of one taxpayer and one bank roll up once" do
    spelled_apart!()

    assert Tax.list_snapshot_holders() == ["clara beispiel", "müller"]

    clara = Tax.holder_summary("Clara Beispiel", 2025)
    assert clara.institutions == ["Bank Zwei", "ISTANBUL BANK"]
    assert clara.missing_institutions == ["Bank Drei"]
    # The Istanbul bank's later statement (300) and the other bank's only one.
    assert {digits(clara.allowance_used), digits(clara.loss_pot_equities)} == {"400", "2000"}

    other = Tax.holder_summary("MÜLLER", 2025)
    assert {other.institutions, digits(other.allowance_used)} == {["BANK EINS"], "200"}
  end

  # User story (G22):
  # As the operator whose statements carry one taxpayer in several spellings,
  # I want one entry for that taxpayer in the Tax page's picker,
  # so that I neither pick half a budget nor see a person twice.
  #
  # Acceptance criteria:
  # - The taxpayer in scope stands in the place of its own entry, in the
  #   spelling the scope has.
  # - A taxpayer without a statement is added in the order of the list.
  test "the picker offers one entry per taxpayer, the one in scope as it is spelled there" do
    spelled_apart!()

    for {scope, choices} <- [
          {"clara beispiel", ["clara beispiel", "müller"]},
          {"CLARA Beispiel", ["CLARA Beispiel", "müller"]},
          {"Mu\u{0308}ller", ["clara beispiel", "Mu\u{0308}ller"]},
          {"Guest", ["clara beispiel", "Guest", "müller"]}
        ],
        do: assert({scope, Tax.holder_choices(scope)} == {scope, choices})
  end
end
