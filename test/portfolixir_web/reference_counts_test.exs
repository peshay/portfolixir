defmodule PortfolixirWeb.ReferenceCountsTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.ReferenceCounts

  # User story (#918, #921; Sprint 18 pick H8):
  # As the operator reading what holds a record on a page,
  # I want every count named in my language, a table the page has no noun
  # for included as "other records",
  # so that a reference the page does not know yet is never dropped from
  # the sentence that says what blocks or freezes the record.
  #
  # Acceptance criteria:
  # - The known tables are named in a fixed order: what a merge carries
  #   first, then research entries and rule versions.
  # - A table without a noun is counted as "1 other record" / "3 other
  #   records", after the known ones, summed over every such table.
  # - The German catalog carries the "other records" plural.
  test "an unknown referencing table is counted as other records, after the named ones" do
    counts = %{
      "policy_rule_versions" => 1,
      "security_quotes" => 840,
      "future_references" => 2,
      "another_table" => 1
    }

    assert ReferenceCounts.parts(counts) == [
             "840 quotes",
             "1 rule version",
             "3 other records"
           ]

    assert ReferenceCounts.parts(%{"transactions" => 12, "future_references" => 1}) == [
             "12 bookings",
             "1 other record"
           ]

    assert ReferenceCounts.parts(counts) |> ReferenceCounts.and_list() ==
             "840 quotes, 1 rule version and 3 other records"

    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    assert ReferenceCounts.parts(counts) == [
             "840 Kurse",
             "1 Regelversion",
             "3 weitere Einträge"
           ]
  end

  # User story (#921, pick H8.3; ADR-0050 §11):
  # As the operator editing a security's currency,
  # I want the refusal to say what the security is booked or priced with,
  # so that I see why the field is fixed.
  #
  # Acceptance criteria:
  # - One sentence in the page's language, each table's count in it.
  test "a frozen field's sentence counts what refers to the record" do
    for {locale, counts, sentence} <- [
          {"en", %{"transactions" => 2, "security_quotes" => 1},
           "is frozen once referenced (2 bookings, 1 quote)"},
          {"en", %{"transactions" => 1}, "is frozen once referenced (1 booking)"},
          {"de", %{"transactions" => 1, "security_quotes" => 2},
           "steht fest, sobald etwas darauf verweist (1 Buchung, 2 Kurse)"}
        ] do
      assert Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
               ReferenceCounts.frozen(counts)
             end) == sentence
    end
  end
end
