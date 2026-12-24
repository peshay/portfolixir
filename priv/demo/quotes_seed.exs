# Seeds deterministic synthetic quote history for every demo security, so the
# screenshot pipeline works fully offline (no market-data sync). Weekly closes
# over ~15 months, seeded RNG, anchored at each security's last trade price.
# Run after importing the demo dataset:
#
#   DATABASE_NAME=portfolixir_demo PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/quotes_seed.exs
#
# A run without the switch stops before it writes anything (offline.exs).
alias Portfolixir.Actor
alias Portfolixir.Catalog
alias Portfolixir.Ledger

Code.eval_file("offline.exs", __DIR__)

:rand.seed(:exsss, {42, 42, 42})

# Today, or the day the review seed runs as.
today = Keyword.get(binding(), :today, Portfolixir.Clock.today())
weeks = 65

# One random stream runs across the securities in the order they are
# visited, so that order decides each one's closes. It is the byte order of
# their names, never the database's collation: an en_US-collated database
# sorts "iShares ..." before "Vanguard ...", a C-collated one after, and the
# closes, the crash benchmark's of the review seed among them, differed with
# it (Sprint 30, CI test job).
for security <- Enum.sort_by(Catalog.list_securities(), & &1.name) do
  anchor =
    Ledger.list_transactions()
    |> Enum.filter(&(&1.security_id == security.id and &1.price))
    |> case do
      [] -> Decimal.new("100")
      txs -> txs |> Enum.max_by(& &1.date, Date) |> Map.fetch!(:price)
    end

  anchor_f = Decimal.to_float(anchor)

  {rows, _price} =
    Enum.map_reduce(weeks..0//-1, anchor_f * (0.82 + :rand.uniform() * 0.1), fn back, price ->
      drift = 1.0 + (:rand.uniform() - 0.47) * 0.05
      next = max(price * drift, 0.01)
      date = Date.add(today, -back * 7)
      {%{date: date, close: Float.round(next, 2) |> Float.to_string()}, next}
    end)

  # The authored, journaled quote path (E25 S6, T-9): a seeded close is a
  # manual close, written as the operator.
  {:ok, _} = Catalog.upsert_quotes(Actor.owner_ui(), security.id, rows)
  IO.puts("quotes seeded: #{security.name}")
end
