defmodule Portfolixir.Ledger.KindProseSyncTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Ledger.Transaction

  # `balance_adjustment` is owned by the dedicated set_balance surface and
  # `split` by the dedicated split flow; every other kind is bookable through
  # the generic create surface.
  @non_generic_kinds ["balance_adjustment", "split"]

  # User story (issue #686):
  # As the operating LLM agent reading the tool's description or the API page,
  # I want each list of the bookable kinds to be the ledger's own,
  # so that no kind is undiscoverable because a hand-kept sentence drifted
  # from the schema, as `tax_refund` once was.
  #
  # Acceptance criteria:
  # - The list in the transactions.create tool's description and the one in
  #   each language's API page name every kind of Transaction.kinds/0 except
  #   the two with a surface of their own, and no other.
  test "every list of the bookable kinds names exactly the ledger's" do
    lists = [
      {"mcp-server/src/tools.ts",
       ~r/Create a transaction of any bookable kind:(.+?)\(balance anchors: set_balance\)/},
      {"docs/integration/api-and-mcp.md",
       ~r/The\s+bookable\s+`type`\s+values\s+are(.+?)\(`balance_adjustment`/s},
      {"docs/de/integration/api-and-mcp.md",
       ~r/Die\s+buchbaren\s+`type`-Werte\s+sind(.+?)\(`balance_adjustment`/s}
    ]

    bookable = Enum.sort(Transaction.kinds() -- @non_generic_kinds)

    for {path, sentence} <- lists do
      list = Regex.run(sentence, File.read!(path), capture: :all_but_first)
      assert list, "#{path} has no list of the bookable kinds"

      named = Regex.scan(~r/[a-z_]+/, hd(list)) |> List.flatten()

      assert Enum.sort(named -- ["and", "und"]) == bookable,
             "#{path}: its list of the bookable kinds is not the ledger's"
    end
  end
end
