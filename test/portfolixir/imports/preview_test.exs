defmodule Portfolixir.Imports.PreviewTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.Preview

  # User story (board ux-design-2026-10-07/01-import-preview):
  # As a local portfolio maintainer previewing a Portfolio Performance import,
  # I want the parsed entries summed up by kind, by unique security and by
  # account pair,
  # so that the preview can say what the apply would create before I commit
  # to it.

  defp preview(entries), do: %Preview{entries: Enum.map(entries, &struct(Entry, &1))}

  # The counts add up to the "Entries" card: a refund split off a row counts
  # under its own kind.
  test "counts_by_kind/1 counts every entry, a split-off refund under its own kind" do
    refund = struct(Entry, kind: "tax_refund")

    file =
      preview([
        [kind: "sell", companion_entries: [refund]],
        [kind: "dividend", companion_entries: [refund]],
        [kind: "buy"]
      ])

    assert Preview.counts_by_kind(file) == %{
             "sell" => 1,
             "dividend" => 1,
             "buy" => 1,
             "tax_refund" => 2
           }
  end

  # By ISIN where a reference has one, else by name and currency, else by all
  # it carries: a WKN or a ticker alone is a security too (E25 S5, F33).
  test "unique_securities/1 lists each security once" do
    rows = [
      {"one ISIN under two names", 1,
       [
         %{isin: "DE0001", name: "A", currency: "EUR"},
         %{isin: "DE0001", name: "A renamed", currency: "USD"}
       ]},
      {"one name in two currencies", 2,
       [%{name: "B", currency: "EUR"}, %{name: "B", currency: "USD"}]},
      {"one name without a currency", 1, [%{name: "C"}, %{name: "C"}]},
      {"one WKN without a name", 1,
       [
         %{isin: nil, wkn: "WORLD1", ticker: nil, name: nil, currency: "EUR"},
         %{isin: nil, wkn: "WORLD1", ticker: nil, name: nil, currency: "EUR"}
       ]},
      {"a WKN and a ticker without a name", 2,
       [
         %{isin: nil, wkn: "WORLD1", ticker: nil, name: nil, currency: "EUR"},
         %{isin: nil, wkn: nil, ticker: "SYN", name: nil, currency: "EUR"}
       ]},
      {"no security", 0, [nil]}
    ]

    for {row, count, securities} <- rows do
      file = preview(Enum.map(securities, &[security: &1]))
      assert Preview.unique_securities(file) == Enum.take(securities, count), row
    end
  end

  test "unique_pp_account_pairs/1 lists each pair once and no empty one" do
    file =
      preview([
        [pp_portfolio_name: "PF", pp_account_name: "Cash"],
        [pp_portfolio_name: "PF", pp_account_name: "Cash"],
        [pp_portfolio_name: "PF", pp_account_name: "Depot"],
        [pp_portfolio_name: nil, pp_account_name: nil]
      ])

    assert Preview.unique_pp_account_pairs(file) == [{"PF", "Cash"}, {"PF", "Depot"}]
  end
end
