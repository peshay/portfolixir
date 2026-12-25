defmodule PortfolixirWeb.TransactionKindLabelTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.PolicyFindings
  alias Portfolixir.Portfolios.PolicyRule
  alias Portfolixir.Portfolios.PolicyRuleVersion
  alias PortfolixirWeb.PolicyRuleLabel
  alias PortfolixirWeb.SecurityEventLabel
  alias PortfolixirWeb.TransactionKindLabel

  # User story (#785, EXPERIENCE.md → Amendment 2026-09-12 → Voice and Tone;
  # ADR-0048 §6; ADR-0049 §1):
  # As a local portfolio maintainer reading a transaction, an event or a
  # policy rule,
  # I want every stored value of a closed set to read as a word in my
  # language,
  # so that no internal slug such as "balance_adjustment" reaches a chip or
  # a row.
  #
  # Acceptance criteria:
  # - Every value of each set has a label in English and in German: never
  #   empty, never with an underscore, and never the slug itself, but for
  #   the values that are English words as they stand.
  # - There is no fallback clause: a value outside the set is refused, not
  #   printed.
  # - The German catalog carries every label: it differs from the English one
  #   but for the values that are one word in both, and one word of each set is
  #   spelt out. The English name of a stated balance is, too.
  test "every value of a closed set reads as a word, and one outside it is refused" do
    sets = [
      # {label, the set, the values that are their own English word, those that
      #  are one word in both languages, {a value, its German word}}
      {&TransactionKindLabel.label/1, Transaction.kinds(), [], ~w(split),
       {"balance_adjustment", "Saldo gesetzt"}},
      {&SecurityEventLabel.kind/1, SecurityEvent.kinds(), [], ~w(halving),
       {"earnings", "Geschäftszahlen"}},
      {&SecurityEventLabel.timing/1, SecurityEvent.timings(), [], [], {"estimated", "Geschätzt"}},
      {&PolicyRuleLabel.measure/1, PolicyRuleVersion.measures(), [], ~w(drift),
       {:weight, "Gewicht"}},
      {&PolicyRuleLabel.subject_type/1, PolicyRuleVersion.subject_types(), [], ~w(cash),
       {:category, "Kategorie"}},
      {&PolicyRuleLabel.kind/1, PolicyRuleVersion.kinds(), [], ~w(band), {:cap, "Obergrenze"}},
      {&PolicyRuleLabel.severity/1, PolicyRuleVersion.severities(), [], [], {:warn, "Warnung"}},
      {&PolicyRuleLabel.window/1, PolicyRuleVersion.windows(), [], [], {"30d", "30 Tage"}},
      {&PolicyRuleLabel.state/1, PolicyFindings.states(), ~w(breached undetermined), [],
       {:undetermined, "nicht bestimmbar"}},
      {&PolicyRuleLabel.status/1, Ecto.Enum.values(PolicyRule, :status), ~w(scheduled retired),
       [], {:in_force, "gilt"}},
      # The reasons a finding gives, which no set in the code holds.
      {&PolicyRuleLabel.reason/1,
       ~w(insufficient_data undefined no_active_plan no_target empty_basis unvalued
          subject_not_found not_measured), [], [], {"no_target", "kein Ziel im Plan"}}
    ]

    for {label, values, own_words, one_word, {sample, german}} <- sets do
      said = fn locale, value ->
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn -> label.(value) end)
      end

      assert values != []

      for locale <- ["en", "de"], value <- values do
        text = said.(locale, value)
        own? = locale == "en" and to_string(value) in own_words

        assert is_binary(text) and text != "", "#{inspect(label)} #{value} in #{locale}"
        refute text =~ "_", "#{inspect(label)} #{value} in #{locale}"

        assert text == to_string(value) == own?,
               "#{inspect(label)} #{value} in #{locale}: #{text}"
      end

      same = for value <- values, said.("de", value) == said.("en", value), do: to_string(value)
      assert {label, same} == {label, one_word}
      assert said.("de", sample) == german
      assert_raise FunctionClauseError, fn -> label.("bogus_value") end
    end

    # A stated balance has a name of its own in English too, which its stored
    # value read as words is not.
    assert Gettext.with_locale(PortfolixirWeb.Gettext, "en", fn ->
             TransactionKindLabel.label("balance_adjustment")
           end) == "Balance snapshot"
  end

  # Acceptance criterion: the German labels are Portfolio Performance's own
  # words for the kinds its export has, and "Saldo gesetzt" for the ledger's
  # own.
  test "a kind's German label is Portfolio Performance's own word" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    german = %{
      "buy" => "Kauf",
      "sell" => "Verkauf",
      "dividend" => "Dividende",
      "interest" => "Zinsen",
      "deposit" => "Einlage",
      "removal" => "Entnahme",
      "fee" => "Gebühren",
      "tax" => "Steuern",
      "tax_refund" => "Steuererstattung",
      "cash_transfer" => "Umbuchung",
      "inbound_delivery" => "Einlieferung",
      "outbound_delivery" => "Auslieferung",
      "security_transfer" => "Wertpapierumbuchung",
      "balance_adjustment" => "Saldo gesetzt"
    }

    assert Map.new(Map.keys(german), &{&1, TransactionKindLabel.label(&1)}) == german
  end

  # A set with a fallback (#785), as the feeds have (catalog/feeds_test.exs):
  # an import can carry a code from outside it, which reads as words, never as
  # the stored value.
  test "an asset-class code never reads as its slug" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "en")

    assert AssetClasses.label("equity") == "Equity"
    assert AssetClasses.label(nil) == ""
    assert AssetClasses.label("some_new_kind") == "Some new kind"

    for {_label, code} <- AssetClasses.options() do
      refute AssetClasses.label(code) == code, code
    end
  end
end
