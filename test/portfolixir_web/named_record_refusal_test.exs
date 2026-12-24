defmodule PortfolixirWeb.NamedRecordRefusalTest do
  # #965: the domain's refusals of the ISIN-change, alias and account-name
  # writes name another record by its kind and id for the agent, its stored
  # name only as data. The operator's screens keep the sentence they showed,
  # the stored name in it: these pins hold each sentence byte for byte, as
  # the Imports page states a refused changeset (`FieldLabel`), and as the
  # security merge dialog states a refused write. Every name is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.IdentifierAliases
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.FieldLabel

  # User story (#965):
  # As the operator reading why an import's ISIN change, a security or an
  # account it creates, or a merge was refused,
  # I want the screen to keep naming the other record as it did, by its name
  # and its number,
  # so that keeping the agent's sentences free of stored names changes
  # nothing on my screen.
  #
  # Acceptance criteria:
  # - Each refused write reads, on the Imports page, the sentence it read
  #   before #965, byte for byte.
  # - The merge's refusal to record an ISIN still live on another security
  #   names the field by its label, not by its key, and reads German in the
  #   German merge dialog (#1191, Sprint 21 γ8; board 08 "found while
  #   drawing" 3).
  test "each refused write names the other record by its name and number" do
    actor = Actor.owner_ui()

    live = security!("Lindwurm Holding", "XS0000400019")
    renamed = security!("Kranich Werke", "XS0000400027")
    {:ok, _alias} = Catalog.record_isin_change(actor, renamed, "XS0000400035")
    fund = security!("Plain Fund", "XS0000400043")

    {:ok, portfolio} = Portfolios.create_portfolio(actor, portfolio("Household"))
    {:ok, other} = Portfolios.create_portfolio(actor, portfolio("Other"))

    cash = renamed!(cash!(portfolio, "Giro"), "Hauptkonto")

    {:ok, depot} =
      Portfolios.create_securities_account(actor, depot(portfolio, cash, "Broker"))

    {:ok, depot} = Portfolios.update_securities_account(actor, depot, %{name: "Hauptdepot"})

    # Stored by an earlier release: an account whose former name is another
    # account's name today.
    reserve = cash!(portfolio, "Reserve")
    spare = cash!(portfolio, "Spare")
    reserve = overwrite!(reserve, former_names: ["Spare"])

    # Two accounts of one former name, each in its portfolio.
    bank_there = renamed!(cash!(other, "Bank"), "Bank 2")
    bank_here = renamed!(cash!(portfolio, "Bank"), "Bank 3")

    {:error, merged} = IdentifierAliases.record_merged_isin(actor, fund, "XS0000400019")

    rows = [
      {"an ISIN change to a live ISIN", Catalog.record_isin_change(actor, fund, "XS0000400019"),
       ~s|New ISIN is already the current ISIN of "Lindwurm Holding" (security ##{live.id})|},
      {"an ISIN change to a former ISIN", Catalog.record_isin_change(actor, fund, "XS0000400027"),
       ~s|New ISIN is recorded as a former ISIN of "Kranich Werke" (security ##{renamed.id})|},
      {"a new security under a former ISIN",
       Catalog.create_security(actor, security("New Fund", "XS0000400027")),
       ~s|ISIN is recorded as a former ISIN of "Kranich Werke" (security ##{renamed.id}); | <>
         "delete that alias or record an ISIN change instead"},
      {"a new cash account under a former name",
       Portfolios.create_cash_account(actor, cash(portfolio, "Giro")),
       ~s|Name is a former name of cash account ##{cash.id} ("Hauptkonto"): an import | <>
         "naming it books there. Remove it from that account's former names first"},
      {"a cash account renamed while its former name is another's",
       Portfolios.update_cash_account(actor, reserve, %{name: "Reserve 2"}),
       ~s|Former names include "Spare", the name of cash account ##{spare.id} in this portfolio|},
      {"a new depot under a former name",
       Portfolios.create_securities_account(actor, depot(portfolio, cash, "Broker")),
       ~s|Name is a former name of securities account ##{depot.id} ("Hauptdepot"): an | <>
         "import naming it books there. Remove it from that account's former names first"},
      {"a cash account moved to a portfolio that has its former name",
       Portfolios.update_cash_account(actor, bank_here, %{portfolio_id: other.id}),
       ~s|Former names include "Bank", a former name of cash account ##{bank_there.id} in this | <>
         "portfolio"},
      {"a merge that records a live ISIN", {:error, merged},
       ~s|Former ISIN is still the current ISIN of "Lindwurm Holding" (security ##{live.id})|}
    ]

    for {name, refusal, sentence} <- rows do
      assert {:error, changeset} = refusal, name
      assert FieldLabel.changeset_message(changeset) == sentence, name
    end

    assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
             FieldLabel.changeset_message(merged)
           end) ==
             "Frühere ISIN ist noch die aktuelle ISIN von „Lindwurm Holding“ (Wertpapier ##{live.id})"
  end

  # User story (#1191, Sprint 21 γ8; board 08, "#1191"):
  # As the operator reading the German interface,
  # I want the refusals that name another security or account — a former
  # name, a former or current ISIN — in German,
  # so that the security dialog, the rename and account dialogs, the Imports
  # page and the merge dialog do not switch to English mid-page.
  #
  # Acceptance criteria:
  # - Each of the ten screen sentences has a German translation in the
  #   `errors` domain, its bindings unchanged, as the board gives it.
  # - The agent's sentence (the API's and the MCP companion's) is not
  #   translated: only the screen's path swaps it (`screen/1`).
  @german [
    {"is still the current ISIN of security #%{security_id}",
     "ist noch die aktuelle ISIN von „Lindwurm Holding“ (Wertpapier #7)"},
    {"is already the current ISIN of security #%{security_id}",
     "ist bereits die aktuelle ISIN von „Lindwurm Holding“ (Wertpapier #7)"},
    {"is recorded as a former ISIN of security #%{security_id}",
     "ist als frühere ISIN von „Lindwurm Holding“ (Wertpapier #7) erfasst"},
    {"is recorded as a former ISIN of security #%{security_id}; delete that alias or " <>
       "record an ISIN change instead",
     "ist als frühere ISIN von „Lindwurm Holding“ (Wertpapier #7) erfasst; diesen Alias " <>
       "löschen oder stattdessen einen ISIN-Wechsel erfassen"},
    {"is a former name of cash account #%{holder_id}: an import naming it books there. " <>
       "Remove it from that account's former names first",
     "ist ein früherer Name von Verrechnungskonto #12 („Tagesgeld“): Ein Import unter " <>
       "diesem Namen bucht dort. Zuerst aus den früheren Namen jenes Kontos entfernen"},
    {"is a former name of securities account #%{holder_id}: an import naming it books " <>
       "there. Remove it from that account's former names first",
     "ist ein früherer Name von Depot #12 („Tagesgeld“): Ein Import unter diesem Namen " <>
       "bucht dort. Zuerst aus den früheren Namen jenes Depots entfernen"},
    {"include the name of cash account #%{holder_id} in this portfolio",
     "enthalten „Festgeld“, den Namen von Verrechnungskonto #12 in diesem Portfolio"},
    {"include a former name of cash account #%{holder_id} in this portfolio",
     "enthalten „Festgeld“, einen früheren Namen von Verrechnungskonto #12 in diesem Portfolio"},
    {"include the name of securities account #%{holder_id} in this portfolio",
     "enthalten „Festgeld“, den Namen von Depot #12 in diesem Portfolio"},
    {"include a former name of securities account #%{holder_id} in this portfolio",
     "enthalten „Festgeld“, einen früheren Namen von Depot #12 in diesem Portfolio"}
  ]

  test "each named refusal reads German on the German screen, the agent's stays English" do
    bindings = [
      security_id: 7,
      security_name: "Lindwurm Holding",
      holder_id: 12,
      holder_name: "Tagesgeld",
      former_name: "Festgeld"
    ]

    for {agent_message, german} <- @german do
      assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
               FieldLabel.translate_error({agent_message, bindings})
             end) == german

      # The agent's own sentence has no German: the API answers it as it is.
      assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
               Gettext.dgettext(PortfolixirWeb.Gettext, "errors", agent_message, bindings)
             end) == Gettext.dgettext(PortfolixirWeb.Gettext, "errors", agent_message, bindings)
    end
  end

  defp security!(name, isin) do
    {:ok, security} = Catalog.create_security(Actor.owner_ui(), security(name, isin))
    security
  end

  defp cash!(portfolio, name) do
    {:ok, account} = Portfolios.create_cash_account(Actor.owner_ui(), cash(portfolio, name))
    account
  end

  defp renamed!(account, name) do
    {:ok, account} = Portfolios.update_cash_account(Actor.owner_ui(), account, %{name: name})
    account
  end

  defp security(name, isin), do: %{name: name, isin: isin, currency_code: "EUR"}
  defp portfolio(name), do: %{name: name, base_currency_code: "EUR"}

  defp cash(portfolio, name),
    do: %{portfolio_id: portfolio.id, name: name, currency_code: "EUR"}

  defp depot(portfolio, cash, name),
    do: %{portfolio_id: portfolio.id, cash_account_id: cash.id, name: name}
end
