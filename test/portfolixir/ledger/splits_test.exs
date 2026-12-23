defmodule Portfolixir.Ledger.SplitsTest do
  # The split flow: one fact about a security, previewed and booked as a row
  # in every portfolio that holds it (ADR-0028). How the ledger stores such a
  # row, and refuses one from elsewhere, is split_transaction_test; the
  # event's delete is split_delete_test, two writers at once are
  # lock_race/security_merge_split_test. Synthetic data only.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 4, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Ledger.Transaction

  @split_on ~D[2026-02-02]
  @no_quotes :insufficient_quotes_to_verify_basis

  defp owner, do: Actor.owner_ui()

  defp world(name),
    do: base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")

  defp split(security, {numerator, denominator}, date \\ @split_on) do
    %{
      security_id: security.id,
      date: date,
      ratio_numerator: numerator,
      ratio_denominator: denominator
    }
  end

  defp split_rows(security),
    do: [security_id: security.id] |> Ledger.list_transactions() |> Enum.filter(&split?/1)

  defp split?(%Transaction{type: type}), do: type == "split"

  # What the holdings read says the world's depot holds today.
  defp held(world, security) do
    world.portfolio.id
    |> Ledger.positions_for_portfolio()
    |> Map.get({world.depot.id, security.id})
    |> plain()
  end

  defp plain(nil), do: nil
  defp plain(figure), do: figure |> Decimal.normalize() |> Decimal.to_string(:normal)

  # A preview's row: whose, held before the split, after it, and today.
  defp shown(row) do
    {row.portfolio_name, plain(row.quantity_before), plain(row.quantity_after),
     plain(row.current_position)}
  end

  # User story (ADR-0028 §1, §5; ADR-0017):
  # As a local portfolio maintainer whose security split across several
  # portfolios,
  # I want one "security X split R on day D" to become one row per portfolio
  # that held it,
  # so that I book the fact once while each portfolio's holding scales from an
  # auditable row of its own.
  #
  # Acceptance criteria:
  # - The preview names each portfolio that held the security with its quantity
  #   before and after and the one it holds then, exact.
  # - The booking stores one split row for each of them, and none where the
  #   security was sold out before; the holdings read what the preview said.
  # - Each row has one journal entry that names who booked it.
  test "a split is booked in every portfolio that holds the security" do
    [first, second, sold_out] = for name <- ["First", "Second", "Sold Out"], do: world(name)
    security = create_security!(name: "Fanout Co", ticker: "FAN")
    bought = ~D[2026-01-02]
    buy!(first, security, quantity: "10", date: bought)
    buy!(second, security, quantity: "4", date: bought)
    buy!(sold_out, security, quantity: "5", date: bought)
    sell!(sold_out, security, quantity: "5", date: ~D[2026-01-10])

    assert {:ok, preview} = Splits.preview_split(split(security, {2, 1}))
    assert {preview.security_id, preview.date} == {security.id, @split_on}
    assert {preview.ratio_numerator, preview.ratio_denominator} == {2, 1}
    assert preview.warnings == [@no_quotes]

    assert Enum.map(preview.portfolios, &shown/1) ==
             [{"First", "10", "20", "20"}, {"Second", "4", "8", "8"}]

    assert Enum.map(preview.portfolios, & &1.portfolio_id) ==
             [first.portfolio.id, second.portfolio.id]

    assert split_rows(security) == []
    agent = Actor.api_token_rw("split-suite")
    assert {:ok, booked} = Splits.book_split(agent, split(security, {2, 1}))

    assert Enum.map(booked, & &1.portfolio_id) == [first.portfolio.id, second.portfolio.id]
    assert Enum.sort(for tx <- split_rows(security), do: tx.id) == for(tx <- booked, do: tx.id)

    for tx <- booked do
      assert %Transaction{type: "split", date: @split_on, currency_code: "EUR"} = tx
      assert tx.security_id == security.id
      assert {tx.split_ratio_numerator, tx.split_ratio_denominator} == {2, 1}

      assert [entry] =
               Journal.list_entries(resource_type: "transaction", resource_id: "#{tx.id}")

      assert {entry.operation, entry.actor_type, entry.actor_label} ==
               {:create, :api_token_rw, "split-suite"}

      assert {entry.after["type"], entry.after["split_ratio_numerator"]} == {"split", 2}
    end

    assert {held(first, security), held(second, security)} == {"20", "8"}
    assert Ledger.positions_for_portfolio(sold_out.portfolio.id) == %{}
  end

  # User story (ADR-0028 §1):
  # As the operator, or the agent passing on what a broker wrote,
  # I want a ratio read as it is sent and kept in its lowest terms,
  # so that one split has one ratio whoever enters it.
  #
  # Acceptance criteria:
  # - 10 for 5 previews and books as 2 for 1, from numbers and from the text a
  #   JSON body carries under string keys.
  # - A part may be as large as its column holds, as a number and as text.
  test "a ratio is kept in its lowest terms, however it is sent" do
    world = world("Ratio")

    as_text =
      &%{
        "security_id" => "#{&1.id}",
        "date" => "2026-02-02",
        "ratio_numerator" => "10",
        "ratio_denominator" => "5"
      }

    # What is sent; the ratio it is kept as and what 10 held become.
    rows = [
      {"10 for 5", &split(&1, {10, 5}), {2, 1}, "20"},
      {"5 for 10", &split(&1, {5, 10}), {1, 2}, "5"},
      {"text under string keys", as_text, {2, 1}, "20"},
      {"the largest part", &split(&1, {2_147_483_647, 1}), {2_147_483_647, 1}, "21474836470"},
      {"the largest part as text", &split(&1, {"2147483647", "1"}), {2_147_483_647, 1},
       "21474836470"}
    ]

    for {name, sent, {numerator, denominator}, quantity} <- rows do
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: "10")

      assert {:ok, preview} = Splits.preview_split(sent.(security)), name

      assert {preview.ratio_numerator, preview.ratio_denominator} == {numerator, denominator},
             name

      assert [{_portfolio, "10", ^quantity, ^quantity}] = Enum.map(preview.portfolios, &shown/1)

      assert {:ok, [tx]} = Splits.book_split(owner(), sent.(security)), name

      assert {tx.split_ratio_numerator, tx.split_ratio_denominator} == {numerator, denominator},
             name

      assert {tx.date, held(world, security)} == {@split_on, quantity}, name
    end
  end

  # User story (ADR-0028 §1, §5):
  # As an API consumer sending unchecked input to the split flow,
  # I want every split that cannot be booked refused with its own reason,
  # so that the shell can say which part of the request is wrong.
  #
  # Acceptance criteria:
  # - A ratio part that is no positive whole number its column holds, a ratio
  #   that changes nothing, an unknown security, an unreadable date and a
  #   security no portfolio holds are refused, each by name; one bought only
  #   from a day ahead is held by nobody yet.
  # - The preview and the booking answer the same, and nothing is stored.
  test "a split that cannot be booked is refused with its reason" do
    world = world("Refusals")
    held = create_security!(name: "Held Co", ticker: "HLD")
    unheld = create_security!(name: "Unheld Co", ticker: "UNH")
    ahead = create_security!(name: "Ahead Co", ticker: "AHD")
    buy!(world, held, quantity: "10")
    buy!(world, ahead, quantity: "3", date: Date.add(Clock.today(), 7))

    rows = [
      {"a part of zero", split(held, {0, 1}), :invalid_ratio},
      {"a negative part", split(held, {2, -3}), :invalid_ratio},
      {"a part that is no number", split(held, {"x", 1}), :invalid_ratio},
      {"a numerator past its column", split(held, {2_147_483_648, 1}), :invalid_ratio},
      {"a denominator past its column", split(held, {1, 2_147_483_648}), :invalid_ratio},
      {"such a part as text", split(held, {"2147483648", 1}), :invalid_ratio},
      {"a zero as text", split(held, {"0", "5"}), :invalid_ratio},
      {"both zero as text", split(held, {"0", "0"}), :invalid_ratio},
      {"one for one", split(held, {1, 1}), :identity_ratio},
      {"five for five", split(held, {5, 5}), :identity_ratio},
      {"an unknown security", %{split(held, {2, 1}) | security_id: ahead.id + 1000},
       :security_not_found},
      {"a date that is none", split(held, {2, 1}, "not-a-date"), :invalid_date},
      {"a security nobody holds", split(unheld, {2, 1}), :no_position},
      {"a security bought from a day ahead", split(ahead, {2, 1}), :no_position}
    ]

    for {name, attrs, reason} <- rows do
      assert {name, Splits.preview_split(attrs)} == {name, {:error, reason}}
      assert {name, Splits.book_split(owner(), attrs)} == {name, {:error, reason}}
    end

    assert Enum.flat_map([held, unheld, ahead], &split_rows/1) == []
  end

  # User story (ADR-0028 §5; #609):
  # As a local portfolio maintainer,
  # I want a split of today accepted and one of tomorrow refused, by my own
  # clock's day,
  # so that a split never scales what is not held yet, and one effective today
  # books in the first hours of the day too.
  test "a split may be dated today, not tomorrow" do
    world = world("Dated")
    security = create_security!(name: "Dated Co", ticker: "DTD")
    buy!(world, security, quantity: "10")
    today = split(security, {2, 1}, Clock.today())
    tomorrow = split(security, {2, 1}, Date.add(Clock.today(), 1))

    assert {:error, :future_effective_date} = Splits.preview_split(tomorrow)
    assert {:error, :future_effective_date} = Splits.book_split(owner(), tomorrow)
    assert {:ok, _preview} = Splits.preview_split(today)
    assert {:ok, [_booked]} = Splits.book_split(owner(), today)
  end

  # User story (ADR-0028 §1; E17 review, finding 5; ADR-0004, amendment of
  # 2026-12-03, point 1):
  # As a maintainer whose imported history may already count in units after the
  # split,
  # I want the preview to say which portfolios the booking would touch and
  # what speaks against it,
  # so that a preview without a warning never ends in a refused booking.
  #
  # Acceptance criteria:
  # - A portfolio is listed when it held the security entering the split's day
  #   or holds it today; one whose only buy is dated ahead is not.
  # - A row is bookable where the portfolio held the security then: the booking
  #   makes a row there, and is refused as `:no_position` where there is none.
  # - A split before the first booking, and one nobody held the security for,
  #   warn by name.
  test "a preview lists who held the security then or holds it now" do
    {here, there} = {world("Here"), world("There")}

    # The bookings; the preview's rows (held before, after, and today; whether
    # the booking makes a row) and what it warns of besides the missing quotes.
    rows = [
      {"bought after the split", [{here, &buy!/3, "30", ~D[2026-02-10]}],
       [{{"Here", "0", "0", "30"}, false}],
       [:effective_date_before_history, :no_position_at_effective_date]},
      {"bought on its day", [{here, &buy!/3, "30", @split_on}],
       [{{"Here", "0", "0", "30"}, false}], [:no_position_at_effective_date]},
      {"sold here before it, bought there after",
       [
         {here, &buy!/3, "10", ~D[2026-01-05]},
         {here, &sell!/3, "10", ~D[2026-01-10]},
         {there, &buy!/3, "5", ~D[2026-02-10]}
       ], [{{"There", "0", "0", "5"}, false}], [:no_position_at_effective_date]},
      {"held here, bought there after",
       [{here, &buy!/3, "3", ~D[2026-01-15]}, {there, &buy!/3, "5", ~D[2026-02-10]}],
       [{{"Here", "3", "6", "6"}, true}, {{"There", "0", "0", "5"}, false}], []},
      {"held here, a buy there dated ahead",
       [{here, &buy!/3, "8", ~D[2026-01-15]}, {there, &buy!/3, "3", Date.add(Clock.today(), 7)}],
       [{{"Here", "8", "16", "16"}, true}], []}
    ]

    for {name, bookings, listed, warnings} <- rows do
      security = create_security!(name: name, ticker: nil)

      for {world, book, quantity, date} <- bookings,
          do: book.(world, security, quantity: quantity, date: date)

      assert {:ok, preview} = Splits.preview_split(split(security, {2, 1})), name

      assert {name, for(row <- preview.portfolios, do: {shown(row), row.bookable})} ==
               {name, listed}

      assert {name, preview.warnings} == {name, warnings ++ [@no_quotes]}

      booked =
        case Splits.book_split(owner(), split(security, {2, 1})) do
          {:ok, rows} -> Enum.map(rows, & &1.portfolio_id)
          {:error, :no_position} -> []
        end

      assert {name, booked} ==
               {name, for(%{bookable: true} = r <- preview.portfolios, do: r.portfolio_id)}
    end
  end

  # User story (E17 review, finding 2; ADR-0028 §1):
  # As a local portfolio maintainer who backdated a buy into a portfolio after
  # booking the security's split, or whose request timed out and was sent
  # again,
  # I want the same split booked again to add only the rows that are missing,
  # so that the late portfolio scales and no split ever counts twice.
  #
  # Acceptance criteria:
  # - Booked again, the split adds a row where the security is held since.
  # - With a row everywhere it is refused, names a row of the event and adds
  #   none.
  test "the same split booked again adds only the missing rows" do
    [first, second, late] = for name <- ["First", "Second", "Late"], do: world(name)
    security = create_security!(name: "Extend Co", ticker: "XTD")
    buy!(first, security, quantity: "10")
    buy!(second, security, quantity: "4")
    assert {:ok, [row, _row]} = Splits.book_split(owner(), split(security, {2, 1}))

    buy!(late, security, quantity: "6", date: ~D[2026-01-15])
    assert {:ok, [added]} = Splits.book_split(owner(), split(security, {4, 2}))
    assert added.portfolio_id == late.portfolio.id
    assert held(late, security) == "12"

    assert {:error, {:existing_split, named}} =
             Splits.book_split(owner(), split(security, {2, 1}))

    assert named.id == row.id
    assert length(split_rows(security)) == 3
    assert for(world <- [first, second, late], do: held(world, security)) == ["20", "8", "12"]
  end

  # User story (E17 review, finding 2):
  # As a maintainer of an auditable quote history,
  # I want a second ratio on a day that already carries a split refused, and
  # said in the preview,
  # so that the quote reads, which take one split per security and day, never
  # meet two.
  test "a day carries one ratio" do
    world = world("Conflict")
    security = create_security!(name: "Conflict Co", ticker: "CFL")
    buy!(world, security, quantity: "10")
    assert {:ok, [%{id: stored}]} = Splits.book_split(owner(), split(security, {2, 1}))

    assert {:ok, preview} = Splits.preview_split(split(security, {3, 1}))
    assert preview.warnings == [:conflicting_split_ratio, @no_quotes]

    assert {:error, {:conflicting_split_ratio, %Transaction{id: ^stored}}} =
             Splits.book_split(owner(), split(security, {3, 1}))

    assert [%{id: ^stored}] = split_rows(security)
  end

  # User story (E17 review, finding 3; ADR-0004, amendment of 2026-12-03,
  # point 1):
  # As a local portfolio maintainer (or the agent) recording a split,
  # I want the preview's position to be the one I hold once the split is
  # booked, a trade dated ahead counted from its day,
  # so that the figure shown before the booking is the one the holdings read
  # after it, and opening the preview again never scales it a second time.
  #
  # Acceptance criteria:
  # - 8 held and a 3:1 split two days ago: the preview states 24 whatever trade
  #   of 3 is dated ahead, and counts one dated today.
  # - Previewed again, the booked split states the same figures and says it is
  #   booked.
  test "a preview's position is the one held once the split is booked" do
    world = world("Position")
    today = Clock.today()

    rows = [
      {"nothing traded since", [], "24"},
      {"a buy a week ahead", [{&buy!/3, 7}], "24"},
      {"a sale a week ahead", [{&sell!/3, 7}], "24"},
      {"a buy tomorrow", [{&buy!/3, 1}], "24"},
      {"a buy today", [{&buy!/3, 0}], "27"},
      {"a sale today", [{&sell!/3, 0}], "21"}
    ]

    for {name, trades, position} <- rows do
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: "8", date: Date.add(today, -30))

      for {book, days} <- trades,
          do: book.(world, security, quantity: "3", date: Date.add(today, days))

      attrs = split(security, {3, 1}, Date.add(today, -2))
      figures = {"Position", "8", "24", position}

      assert {:ok, %{portfolios: [row], warnings: [@no_quotes]}} = Splits.preview_split(attrs)
      assert {name, shown(row), row.already_booked} == {name, figures, false}

      assert {:ok, [_split]} = Splits.book_split(owner(), attrs)
      assert {name, held(world, security)} == {name, position}

      assert {:ok, %{portfolios: [row], warnings: [:already_booked, @no_quotes]}} =
               Splits.preview_split(attrs)

      assert {name, shown(row), row.already_booked} == {name, figures, true}
    end
  end

  # User story (E25 S4, G12):
  # As the operator (or the agent) booking a security's splits,
  # I want a split refused when it would take the security's splits, taken
  # together, past a bound no real share history reaches,
  # so that quantities and values stay inside what every later read can
  # compute.
  #
  # Acceptance criteria:
  # - Each booked split counts by its own magnitude (2:1 and 1:2 both count
  #   2), and the product over the security's splits, the new one included,
  #   may reach 10^12 but not pass it: past it, preview and book answer
  #   {:error, :cumulative_factor_out_of_range} and nothing is written.
  # - Re-booking an identical split extends it without counting it twice.
  test "a split that takes the cumulative factor past the bound is refused" do
    {world, other} = {world("Factor"), world("Factor Other")}
    security = create_security!(name: "Factor Co", ticker: "FCO")
    buy!(world, security, quantity: "10")
    grown = split(security, {1_000_000, 1}, ~D[2026-01-10])

    assert {:ok, [_grown]} = Splits.book_split(owner(), grown)

    assert {:ok, [_shrunk]} =
             Splits.book_split(owner(), split(security, {1, 1_000_000}, ~D[2026-01-20]))

    past = split(security, {2, 1})
    assert {:error, :cumulative_factor_out_of_range} = Splits.preview_split(past)
    assert {:error, :cumulative_factor_out_of_range} = Splits.book_split(owner(), past)
    assert length(split_rows(security)) == 2

    buy!(other, security, quantity: "1", date: ~D[2026-01-05])
    assert {:ok, [_extended]} = Splits.book_split(owner(), grown)
  end

  # User story (ADR-0028 §2, misclassification guard, #590):
  # As a maintainer previewing a split,
  # I want to see the stored closes around its day, and to be warned when they
  # do not move as their source says they should,
  # so that quotes the provider has adjusted already are not adjusted again.
  # Every verdict the closes can give is quote_adjustment_test.
  #
  # Acceptance criteria:
  # - Closes that fall tenfold fit a 10:1 split where they are kept as traded,
  #   and contradict it where a provider adjusts them; the security's own word
  #   that its quotes are raw settles it.
  # - The preview lists the closes within the window it judges, no others.
  test "a preview checks the closes around the split against their basis" do
    world = world("Basis")
    window = QuoteAdjustment.basis_check_window_days()

    rows = [
      {"closes typed in", "manual", false, {:consistent, :raw}, []},
      {"a provider's closes", "coingecko", false, {:contradiction, :provider_mirror},
       [:quote_basis_contradiction]},
      {"a provider's closes said to be raw", "coingecko", true, {:consistent, :raw}, []}
    ]

    for {name, source, raw?, {status, basis}, warnings} <- rows do
      security = create_security!(name: name, ticker: nil)
      buy!(world, security, quantity: "10")
      {:ok, _} = Catalog.update_security(owner(), security, %{treat_quotes_as_raw: raw?})
      put_quote!(security, Date.add(@split_on, -window - 1), "90", source)
      put_quote!(security, ~D[2026-02-01], "100", source)
      put_quote!(security, @split_on, "10", source)
      put_quote!(security, Date.add(@split_on, window + 1), "9", source)

      assert {:ok, preview} = Splits.preview_split(split(security, {10, 1}))
      check = preview.quote_basis_check

      assert {name, check.status, check.expected_basis, check.observed} ==
               {name, status, basis, :jump}

      assert {name, preview.warnings} == {name, warnings}

      assert for(
               quote <- preview.quotes_around,
               do: {quote.date, plain(quote.close), quote.source}
             ) ==
               [{~D[2026-02-01], "100", source}, {@split_on, "10", source}]
    end
  end
end
