defmodule PortfolixirWeb.Journal.RowTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Journal.Entry
  alias PortfolixirWeb.Journal.Row

  # The kinds a writer files under, in the order the kind select offers them:
  # the kind, its word in English and in German, and the page its entry 9
  # links. Every image these rows read names its security 12 and its
  # classification 3.
  @kinds [
    {"transaction", "Transaction", "Transaktion", "/transactions"},
    {"security", "Security", "Wertpapier", "/securities/9"},
    {"security_quotes", "Quotes", "Kurse", "/securities/9"},
    {"logo_fetch", "Logo fetch", "Logo-Abruf", "/securities/12"},
    {"security_event", "Security event", "Termin", "/securities/12"},
    {"security_note", "Research note", "Research-Notiz", "/securities/12"},
    {"prediction", "Prediction", "Prognose", nil},
    {"security_identifier_alias", "Former ISIN", "Frühere ISIN", "/securities/12"},
    {"security_category_assignment", "Category assignment", "Kategorie-Zuordnung",
     "/securities/12"},
    {"cash_account", "Cash account", "Verrechnungskonto", "/portfolios"},
    {"securities_account", "Depot", "Depot", "/portfolios"},
    {"cash_account_bucket_assignment", "Cash account buckets", "Buckets des Verrechnungskontos",
     "/portfolios"},
    {"depot_bucket_assignment", "Depot buckets", "Buckets des Depots", "/portfolios"},
    {"position_bucket_override", "Position buckets", "Buckets der Position", "/portfolios"},
    {"portfolio", "Portfolio", "Portfolio", nil},
    {"bucket", "Bucket", "Bucket", "/buckets"},
    {"view", "View", "Ansicht", "/buckets"},
    {"classification", "Classification", "Klassifizierung", "/classifications/9"},
    {"category", "Category", "Kategorie", "/classifications/3"},
    {"target", "Target weight", "Soll-Gewicht", "/portfolio?tab=allocation"},
    {"target_plan", "Target plan", "Soll-Plan", "/portfolio?tab=allocation"},
    {"policy_rule", "Rule", "Regel", "/risk"},
    {"policy_rule_version", "Rule version", "Regelversion", "/risk"},
    {"crash_window_name", "Crash window name", "Name eines Crash-Fensters", "/risk#risk-crashes"},
    {"crash_manual_window", "Manual crash window", "Manuelles Crash-Fenster",
     "/risk#risk-crashes"},
    {"snapshot", "Snapshot", "Snapshot", "/snapshots?snapshot=9"},
    {"dashboard", "Dashboard", "Dashboard", nil},
    {"period", "Period", "Zeitraum", nil},
    {"tax_statement_snapshot", "Recorded statement", "Erfasste Abrechnung", "/tax"},
    {"tax_profile", "Tax profile", "Steuerprofil", "/tax"},
    {"tax_parameters", "Tax parameters", "Steuerparameter", "/tax"},
    {"allowance_order", "Allowance order", "Freistellungsauftrag", "/tax"},
    {"setting", "Setting", "Einstellung", nil},
    {"merge_record", "Merge", "Zusammenführung", "/portfolios?merge=9#merge-records"},
    {"retired_import_hash", "Retired import row", "Entfernte Importzeile", nil}
  ]

  # User story:
  # As the operator reading and filtering the audit journal,
  # I want every kind of entry offered in the kind select, named in my
  # language and linked to the page that shows it,
  # so that no writer's entries read as a code or lead nowhere unnoticed.
  test "every kind is offered, named and linked" do
    assert Row.kinds() == Enum.map(@kinds, &elem(&1, 0))

    for {kind, english, german, href} <- @kinds do
      stored = entry(kind, after: %{"security_id" => 12, "classification_id" => 3})

      assert Row.kind_label(kind) == english
      assert in_german(fn -> Row.kind_label(kind) end) == german, kind
      assert Row.build(stored).href == href, "#{kind} links #{inspect(Row.build(stored).href)}"
      assert Row.build(%{stored | operation: :delete}).href == nil, "a deleted #{kind} is linked"
    end

    assert Row.kind_label("a_later_kind") == "a_later_kind"
  end

  # User story (Sprint 23 V3):
  # As the operator reading the audit journal,
  # I want each entry named by what its stored image holds,
  # so that I see which record changed without opening it.
  test "an entry reads its kind, its id and the name its image holds" do
    names = [
      {"a stored name", entry("dashboard", after: %{"name" => "Synthetic Board"}),
       "Dashboard 9 · Synthetic Board", "Dashboard 9 · Synthetic Board"},
      {"an empty name", entry("dashboard", after: %{"name" => ""}), "Dashboard 9", "Dashboard 9"},
      {"no after-image: the before-image's name",
       entry("policy_rule", operation: :update, before: %{"name" => "Cash ceiling"}),
       "Rule 9 · Cash ceiling", "Regel 9 · Cash ceiling"},
      {"a delete: the before-image's name, whatever the after-image holds",
       entry("policy_rule",
         operation: :delete,
         before: %{"name" => "Cash ceiling"},
         after: %{"name" => "Later"}
       ), "Rule 9 · Cash ceiling", "Regel 9 · Cash ceiling"},
      {"no image at all", entry("policy_rule", []), "Rule 9", "Regel 9"},
      {"no id", entry("setting", resource_id: nil), "Setting", "Einstellung"},
      {"a booking by its kind and day",
       entry("transaction", after: %{"type" => "deposit", "date" => "2026-05-05"}),
       "Transaction 9 · Deposit 2026-05-05", "Transaktion 9 · Einlage 05.05.2026"},
      {"a booking without a readable day",
       entry("transaction", after: %{"type" => "deposit", "date" => "not a date"}),
       "Transaction 9 · Deposit", "Transaktion 9 · Einlage"},
      {"a booking of a kind the ledger no longer knows",
       entry("transaction", after: %{"type" => "barter", "date" => "2026-05-05"}),
       "Transaction 9 · barter 2026-05-05", "Transaktion 9 · barter 05.05.2026"},
      {"a statement by its institution",
       entry("tax_statement_snapshot", after: %{"institution" => "Beispiel Direktbank"}),
       "Recorded statement 9 · Beispiel Direktbank",
       "Erfasste Abrechnung 9 · Beispiel Direktbank"},
      {"a merge of cash accounts", entry("merge_record", after: %{"kind" => "cash_account"}),
       "Merge 9 · Cash accounts", "Zusammenführung 9 · Verrechnungskonten"},
      {"a merge of depots", entry("merge_record", after: %{"kind" => "securities_account"}),
       "Merge 9 · Depots", "Zusammenführung 9 · Depots"},
      {"a merge of securities", entry("merge_record", after: %{"kind" => "security"}),
       "Merge 9 · Securities", "Zusammenführung 9 · Wertpapiere"},
      {"a merge of a kind no label knows", entry("merge_record", after: %{"kind" => "unknown"}),
       "Merge 9", "Zusammenführung 9"},
      {"a note by its security's name", entry("security_note", after: %{"security_id" => 12}),
       "Research note 9 · Alder Creek Fund", "Research-Notiz 9 · Alder Creek Fund"},
      {"a note on a security that is gone", entry("security_note", after: %{"security_id" => 13}),
       "Research note 9 · Security 13", "Research-Notiz 9 · Wertpapier 13"},
      {"a logo fetch by its security's name", entry("logo_fetch", after: %{"security_id" => 14}),
       "Logo fetch 9 · Birch Hollow SE", "Logo-Abruf 9 · Birch Hollow SE"}
    ]

    security_names = %{12 => "Alder Creek Fund", 14 => "Birch Hollow SE"}

    for {row, stored, english, german} <- names do
      assert Row.build(stored, security_names).entity == english, row
      assert in_german(fn -> Row.build(stored, security_names).entity end) == german, row
    end

    # The names the page looks up for these entries, in one read.
    assert names |> Enum.map(&elem(&1, 1)) |> Row.security_ids() == [12, 13, 14]
  end

  defp entry(kind, fields) do
    struct!(
      %Entry{
        id: 1,
        actor_type: :owner_ui,
        operation: :create,
        resource_type: kind,
        resource_id: "9",
        inserted_at: ~U[2026-11-02 18:00:23.000000Z]
      },
      fields
    )
  end

  defp in_german(read), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", read)
end
