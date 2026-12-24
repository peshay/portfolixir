defmodule Portfolixir.Imports.ApplierSecurityLadderTest do
  # Risk-tier: import idempotency (ADR-0036; ADR-0029 §2, §3 and §5). How an
  # apply decides which security a row names, when it leaves the row to the
  # operator, and what makes it abort. The rungs themselves are tables of
  # security_resolver_test.exs; here a whole file is read and applied.
  #
  # The exports are synthetic: every name, amount and identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [assign!: 2, base_world: 0, category!: 2, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Ledger

  setup do
    %{portfolio: base_world().portfolio}
  end

  defp security!(attrs) do
    attrs = Map.merge(%{name: "Example AG", currency_code: "EUR"}, Map.new(attrs))
    {:ok, security} = Catalog.create_security(Actor.owner_ui(), attrs)
    security
  end

  # `security` with strategy configuration: a category of a tree of its own.
  defp configured!(security) do
    assign!(security, category!(tree!("Strategy #{security.id}"), "Core"))
    security
  end

  defp isin_changed!(security, isin) do
    {:ok, %{security: changed}} = Catalog.record_isin_change(Actor.owner_ui(), security, isin)
    changed
  end

  # A purchase of ten on 2024-04-`day`: `ids` are the security's identifiers
  # as the file spells them, `fields` the row's own keys.
  defp buy(day, name, ids \\ [], fields \\ %{}) do
    security =
      for {key, value} <- ids, into: %{"name" => name, "currency" => "EUR"} do
        {to_string(key), value}
      end

    purchase({"File Depot", "File Cash"}, security, {"10", "1500.00"}, day(day), fields)
  end

  defp day(day), do: Date.to_iso8601(Date.new!(2024, 4, day))

  defp file(rows), do: rows |> json() |> parse!()

  defp attempt_on(file, portfolio, params),
    do: attempt(file, Map.merge(%{portfolio_id: portfolio.id}, Map.new(params)))

  # The preview's resolutions, by the ISIN the file names, else the name.
  defp plan(file) do
    %{resolutions: resolutions} = Imports.resolve_securities(file)
    Map.new(resolutions, &{&1.ref.isin || &1.ref.name, &1})
  end

  # The key of the only security `file` names.
  defp key(file) do
    [resolution] = Map.values(plan(file))
    resolution.key
  end

  defp booked, do: Ledger.list_transactions() |> Enum.sort_by(& &1.date, Date)

  describe "a row the ladder decides" do
    # User story:
    # As a local portfolio maintainer re-importing an export,
    # I want a security I renamed matched by its identifiers,
    # so that a rename never mints a duplicate, and never overwrites my name.
    test "a renamed security takes the booking by its WKN and keeps its stored name",
         %{portfolio: portfolio} do
      security = security!(wkn: "ABC123")
      result = apply!(file([buy(1, "Renamed AG", wkn: "abc123")]), portfolio)

      assert {result.created_securities, result.created_transactions} == {0, 1}
      assert result.resolved_security_ids == [security.id]
      assert Enum.map(booked(), & &1.security_id) == [security.id]
      assert Catalog.get_security!(security.id).name == "Example AG"
    end

    # User story (security review 2026-10-12, H12):
    # As the operator importing a file that names my configured security,
    # I want a row whose name differs from it only by a character I cannot see
    # booked on that security,
    # so that an import never books onto a twin I cannot tell apart.
    test "a CSV row naming the security with an invisible character books on it",
         %{portfolio: portfolio} do
      security = configured!(security!(name: "Config AG"))

      file =
        parse!(
          csv([
            "2024-03-05 10:01:00;Kauf;Config AG\u034F;10;10,00;100,00;;;100,00;Test-Depot;Test-Cash;;"
          ]),
          "synthetic.csv"
        )

      assert %{"Config AG" => row} = plan(file)
      assert row.matched == %{security_id: security.id, tier: :name}

      result = apply!(file, portfolio)
      assert {result.created_securities, result.created_transactions} == {0, 1}
      assert result.resolved_security_ids == [security.id]
    end

    # User story (ADR-0029 §2 tier 1, §3):
    # As a local portfolio maintainer who recorded an ISIN change,
    # I want an export that still carries the retired ISIN booked on the same
    # security and labelled so,
    # so that I see which rows came through the former ISIN.
    test "a row with a recorded former ISIN books on its security, labelled",
         %{portfolio: portfolio} do
      security = isin_changed!(security!(isin: isin("XL", 1)), isin("XL", 2))
      result = apply!(file([buy(1, "Example AG", isin: isin("XL", 1))]), portfolio)

      assert {result.created_securities, result.created_transactions} == {0, 1}

      assert result.alias_matches == [
               %{row: 1, former_isin: isin("XL", 1), security_id: security.id}
             ]

      assert Enum.map(booked(), & &1.security_id) == [security.id]
    end

    # User story (#533, ADR-0029 §5):
    # As a local portfolio maintainer who recorded an ISIN change,
    # I want a new export with the new ISIN and an old one with the former
    # ISIN both to book nothing, however either writes its decimals,
    # so that the change mints no second booking and no second security.
    test "after an ISIN change an export with either ISIN books nothing",
         %{portfolio: portfolio} do
      drifted = fn isin ->
        security = %{"name" => "Example AG", "currency" => "EUR", "isin" => isin}
        accounts = {"File Depot", "File Cash"}
        file([purchase(accounts, security, {"10.0", "1500"}, day(1))])
      end

      apply!(file([buy(1, "Example AG", isin: isin("XL", 1))]), portfolio)
      [%{security_id: id}] = booked()
      isin_changed!(Catalog.get_security!(id), isin("XL", 2))

      former = %{row: 1, former_isin: isin("XL", 1), security_id: id}

      for {export, isin, labelled} <- [
            {"a new export", isin("XL", 2), []},
            {"an old export", isin("XL", 1), [former]}
          ] do
        assert {{:ok, result}, wrote} = attempt_on(drifted.(isin), portfolio, [])
        assert {export, wrote} == {export, %{}}
        assert {export, Enum.map(result.duplicate_entries, & &1.row)} == {export, [1]}
        assert {export, result.alias_matches} == {export, labelled}
      end

      assert Catalog.get_security!(id).isin == isin("XL", 2)
    end

    # User story (ADR-0029 §2, several references to one security):
    # As a local portfolio maintainer whose export lists one paper under both
    # its old and its new ISIN,
    # I want the two rows of one booking booked once, and the second named,
    # so that an identity change never doubles a booking.
    test "one booking under the old and the new ISIN books once, and says so",
         %{portfolio: portfolio} do
      security = isin_changed!(security!(isin: isin("XL", 1)), isin("XL", 2))
      rows = for n <- [1, 2], do: buy(1, "Example AG", isin: isin("XL", n))
      result = apply!(file(rows), portfolio)

      assert {result.created_transactions, result.skipped_duplicates} == {1, 1}
      assert [%{row: 2}] = result.collapsed_duplicates
      assert Enum.map(booked(), & &1.security_id) == [security.id]
    end

    # User story:
    # As a local portfolio maintainer,
    # I want two bookings of one day that differ only in their time kept as
    # two, though the ledger stores no time,
    # so that the rule that skips duplicates drops none of them.
    test "two bookings of one day that differ only in their time both book, once",
         %{portfolio: portfolio} do
      at = &%{"time" => &1}

      kinds = [
        {"purchases", &buy(1, "Twin AG", [], at.(&1))},
        {"deposits", &deposit("File Cash", "500.00", day(1), at.(&1))}
      ]

      for {kind, row} <- kinds do
        twins = file([row.("10:00"), row.("10:05")])
        result = apply!(twins, portfolio)

        assert {kind, result.created_transactions, result.skipped_duplicates} == {kind, 2, 0}
        assert {kind, result.collapsed_duplicates} == {kind, []}
        assert {kind, redrop!(twins, portfolio)} == {kind, %{1 => :hash, 2 => :hash}}
      end
    end
  end

  describe "a row the ladder leaves to the operator" do
    # User story (ADR-0029 §2):
    # As a local portfolio maintainer,
    # I want a row whose security is doubtful reported and not booked, while
    # the rows beside it are,
    # so that no import merges two securities, creates a second one or
    # strands my configuration without my word.
    test "a doubtful row is reported by its cause and the row beside it books",
         %{portfolio: portfolio} do
      for name <- ["Share Class A", "Share Class B"], do: security!(name: name, wkn: "AMB001")
      %{id: other} = security!(isin: isin("XL", 1), wkn: "WRG111")
      %{id: named} = security!(name: "Named AG")
      %{id: at_risk} = configured!(security!(name: "Config AG", currency_code: "USD"))

      doubtful = [
        {{"Ambiguous", wkn: "AMB001"}, {:ambiguous, :wkn, 2},
         "ambiguous match: 2 existing securities share the WKN"},
        {{"X", wkn: "WRG111", isin: isin("XL", 2)},
         {:identifier_veto, %{id: other, name: "Example AG"}},
         ~s[conflicts with "Example AG" (security ##{other}) on a stronger identifier — ] <>
           "possibly an unrecorded ISIN change (ADR-0029 §3)"},
        {{"Named AG", wkn: "WRG111"},
         {:cross_tier, [%{id: other, name: "Example AG"}, %{id: named, name: "Named AG"}]},
         "identifiers point at different existing securities: " <>
           ~s["Example AG" (##{other}), "Named AG" (##{named})]},
        {{"Config AG", []}, {:config_at_risk, [%{id: at_risk, name: "Config AG"}]},
         "creating it would strand strategy configuration (category assignments or position " <>
           ~s[targets) on: "Config AG" (##{at_risk}) — requires an explicit decision]}
      ]

      for {{{name, ids}, cause, reason}, n} <- Enum.with_index(doubtful, 1) do
        file = file([buy(n, name, ids), buy(n, "Clean AG #{n}")])
        assert {{:ok, result}, wrote} = attempt_on(file, portfolio, [])

        assert [%{row: 1, cause: ^cause, reason: ^reason}] = result.unresolved_entries
        # The clean row creates its security; the first file the accounts too.
        assert {cause, Map.take(wrote, [:bookings, :securities])} ==
                 {cause, %{bookings: 1, securities: 1}}
      end

      assert Enum.map(booked(), &Catalog.get_security!(&1.security_id).name) ==
               ["Clean AG 1", "Clean AG 2", "Clean AG 3", "Clean AG 4"]
    end

    # User story (E25 S5, F37):
    # As the operator importing a sale that carries a tax refund,
    # I want the refund left with its sale when the sale is left to me,
    # so that no refund is booked without the trade it belongs to.
    test "a refund split off a doubtful row is reported with it and books nothing",
         %{portfolio: portfolio} do
      for name <- ["Share Class A", "Share Class B"], do: security!(name: name, wkn: "AMB001")
      row = buy(1, "Ambiguous", wkn: "AMB001")

      refunded = %{
        "type" => "SALE",
        "units" => [%{"type" => "TAX", "amount" => num("-4.20")}]
      }

      file = file([Map.merge(row, refunded)])
      assert [%Entry{companion_entries: [%Entry{kind: "tax_refund"}]}] = file.entries
      assert {{:ok, result}, wrote} = attempt_on(file, portfolio, [])

      assert [%{row: 1} = sale, %{row: "1.tax_refund.1"} = refund] =
               Enum.sort_by(result.unresolved_entries, &to_string(&1.row))

      assert sale.reason =~ "ambiguous"
      assert {refund.key, refund.reason} == {sale.key, sale.reason}
      assert Map.get(wrote, :bookings, 0) == 0
    end
  end

  describe "the operator's choice for a row" do
    # User story:
    # As a local portfolio maintainer, or an API client,
    # I want to book a doubtful row onto the security I choose,
    # so that a decision can be taken without weakening the rule that asks
    # for it.
    test "a row mapped onto a chosen security books there, reported as an override",
         %{portfolio: portfolio} do
      chosen = security!(name: "Share Class A", wkn: "AMB001")
      security!(name: "Share Class B", wkn: "AMB001")
      file = file([buy(1, "Ambiguous", wkn: "AMB001")])
      mappings = %{key(file) => {:existing, chosen.id}}

      assert {{:ok, result}, %{bookings: 1} = wrote} =
               attempt_on(file, portfolio, security_mappings: mappings)

      refute Map.has_key?(wrote, :securities)
      assert result.unresolved_entries == []

      assert result.security_overrides == [
               %{key: key(file), security_id: chosen.id, recorded_isin_change: false}
             ]

      assert Enum.map(booked(), & &1.security_id) == [chosen.id]
    end

    test "a chosen creation creates a security beside its configured namesake",
         %{portfolio: portfolio} do
      configured!(security!(name: "Config AG", currency_code: "USD"))
      file = file([buy(1, "Config AG")])

      assert {{:ok, result}, %{bookings: 1, securities: 1}} =
               attempt_on(file, portfolio, security_mappings: %{key(file) => :create})

      assert result.unresolved_entries == []
    end

    # A row after the recorded change still books on its own security, and a
    # second name of the new ISIN, mapped alike, finds the change made.
    test "a mapping can record the file's ISIN as an ISIN change and book there",
         %{portfolio: portfolio} do
      existing = security!(isin: isin("XL", 1), wkn: "WRG111")
      other = security!(name: "Other AG", wkn: "OTH222")
      changed = [wkn: "WRG111", isin: isin("XL", 2)]

      file =
        file([
          buy(1, "X", changed),
          buy(2, "Other AG", wkn: "OTH222"),
          buy(3, "X Holding", changed)
        ])

      %{resolutions: resolutions} = Imports.resolve_securities(file)
      assert [first, second] = for(%{status: :needs_decision} = row <- resolutions, do: row.key)
      choice = {:existing, existing.id, :record_isin_change}
      mappings = %{first => choice, second => choice}

      assert {{:ok, result}, %{bookings: 3} = wrote} =
               attempt_on(file, portfolio, security_mappings: mappings)

      refute Map.has_key?(wrote, :securities)
      assert result.unresolved_entries == []

      assert result.security_overrides == [
               %{key: first, security_id: existing.id, recorded_isin_change: true},
               %{key: second, security_id: existing.id, recorded_isin_change: false}
             ]

      updated = Catalog.get_security!(existing.id)
      assert updated.isin == isin("XL", 2)
      assert [%{former_isin: former}] = Catalog.list_identifier_aliases(updated)
      assert former == isin("XL", 1)
      assert Enum.map(booked(), & &1.security_id) == [existing.id, other.id, existing.id]
    end

    # User story (ADR-0029 §3):
    # As the operator mapping a row of an old export, which carries the former
    # ISIN of the security I choose,
    # I want the ISIN change I ask for left out where it is recorded already,
    # so that no old export turns the stored ISIN back.
    test "a mapping by a security's own former ISIN leaves its stored ISIN",
         %{portfolio: portfolio} do
      changed = isin_changed!(security!(isin: isin("XL", 1)), isin("XL", 2))
      security!(name: "Other AG", wkn: "OTH222")
      file = file([buy(1, "Example AG", wkn: "OTH222", isin: isin("XL", 1))])
      mappings = %{key(file) => {:existing, changed.id, :record_isin_change}}

      assert {{:ok, result}, %{bookings: 1}} =
               attempt_on(file, portfolio, security_mappings: mappings)

      assert result.security_overrides == [
               %{key: key(file), security_id: changed.id, recorded_isin_change: false}
             ]

      stored = Catalog.get_security!(changed.id)
      assert stored.isin == isin("XL", 2)
      assert [%{former_isin: former}] = Catalog.list_identifier_aliases(stored)
      assert former == isin("XL", 1)
    end

    # User story:
    # As the operator of an instance an API client writes to,
    # I want a mapping the preview never offers refused before anything is
    # written,
    # so that a malformed choice books nothing anywhere.
    test "a mapping of an unknown shape or onto no security is refused and writes nothing",
         %{portfolio: portfolio} do
      file = file([buy(1, "New AG")])
      key = key(file)

      for mapping <- [
            {:existing, "42"},
            :skip,
            {:existing, 42, :rename},
            {:existing, 999_999}
          ] do
        assert {mapping, attempt_on(file, portfolio, security_mappings: %{key => mapping})} ==
                 {mapping, {{:error, {:invalid_security_mapping, key}}, %{}}}
      end
    end

    # User story (E25 S5, F36; #923):
    # As the operator,
    # I want an apply refused as a whole when one key would stand for two
    # securities, also when every row of the file is already imported,
    # so that no decision lands on a security I did not decide.
    test "a key that stands for two securities refuses the file, fresh or imported",
         %{portfolio: portfolio} do
      file = file([buy(1, "One", ticker: "A"), buy(1, "Two", ticker: "B")])
      collision = {:error, {:security_key_collision, "0000"}}
      one_key = [security_key: fn _ref -> "0000" end]

      assert {"fresh", attempt_on(file, portfolio, one_key)} == {"fresh", {collision, %{}}}

      apply!(file, portfolio)
      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)
      assert [%{hash: 1, new: 0}, %{hash: 1, new: 0}] = Map.values(counts.securities)

      assert {"imported", attempt_on(file, portfolio, one_key)} == {"imported", {collision, %{}}}
    end
  end

  describe "what the preview showed and the apply does" do
    # User story (ADR-0029 §2):
    # As a local portfolio maintainer whose preview sat open while the data
    # changed,
    # I want the apply to abort when a row no longer resolves as I approved,
    # so that my consent cannot go stale. The row before it is booked by
    # then, and the abort takes it back.
    test "a row that no longer resolves as approved aborts the whole apply",
         %{portfolio: portfolio} do
      moved = security!(isin: isin("XL", 1))

      rows = [
        {"its ISIN moved to another security", {"Example AG", isin: isin("XL", 1)},
         fn ->
           {:ok, _} = Catalog.update_security(Actor.owner_ui(), moved, %{isin: isin("XL", 2)})
           security!(name: "Impostor AG", isin: isin("XL", 1))
         end},
        {"its creation came to stand beside a configured namesake", {"Emergent AG", []},
         fn -> configured!(security!(name: "Emergent AG", currency_code: "USD")) end}
      ]

      for {what, {name, ids}, change} <- rows do
        file = file([buy(1, "Clean AG"), buy(2, name, ids)])
        plan = plan(file)
        approved = for {_label, row} <- plan, into: %{}, do: {row.key, row.approval}
        change.()

        assert {what, attempt_on(file, portfolio, approved_resolutions: approved)} ==
                 {what, {{:error, {:resolution_diverged, plan[ids[:isin] || name].key}}, %{}}}
      end
    end

    test "a security the approval never named aborts the whole apply", %{portfolio: portfolio} do
      security!(isin: isin("XL", 1))
      file = file([buy(1, "Clean AG"), buy(2, "Example AG", isin: isin("XL", 1))])
      %{"Clean AG" => clean} = plan = plan(file)

      assert attempt_on(file, portfolio, approved_resolutions: %{clean.key => clean.approval}) ==
               {{:error, {:resolution_diverged, plan[isin("XL", 1)].key}}, %{}}
    end

    # User story (#1203, Sprint 21 α9):
    # As the operator confirming a file that creates a security on one row
    # and names one alike on a later row,
    # I want the preview to say what the apply will do with the later row,
    # so that what I confirm is what is booked.
    test "a later row resolves in the preview as the apply resolves it",
         %{portfolio: portfolio} do
      stored = security!(name: "Baz Holding")

      files = [
        {"another ISIN than the creation of its name",
         [buy(1, "Foo AG", isin: isin("XL", 1)), buy(2, "Foo AG", isin: isin("XL", 2))],
         [:create, {:identifier_veto, ["Foo AG"]}]},
        {"the name of the creation",
         [buy(3, "Bar Holding", isin: isin("XL", 3)), buy(4, "Bar Holding")],
         [:create, {:name, "Bar Holding"}]},
        {"the WKN of the creation and a stored name",
         [buy(5, "Foo Neu AG", wkn: "FN0001"), buy(6, "Baz Holding", wkn: "FN0001")],
         [:create, {:cross_tier, ["Baz Holding", "Foo Neu AG"]}]}
      ]

      for {what, rows, expected} <- files do
        file = file(rows)
        shown = file |> plan() |> Map.values() |> Enum.sort_by(& &1.rows)
        assert {what, Enum.map(shown, & &1.rows)} == {what, [[1], [2]]}
        assert {what, Enum.map(shown, &shown/1)} == {what, expected}

        before = booked()
        result = apply!(file, portfolio)
        [first | later] = booked() -- before
        assert {what, result.created_securities} == {what, 1}

        # The row the preview matched books on the creation; the one it puts
        # up for decision is left out.
        case List.last(expected) do
          {:name, _name} ->
            assert {what, Enum.map(later, & &1.security_id)} == {what, [first.security_id]}
            assert {what, result.unresolved_entries} == {what, []}

          {_conflict, _candidates} ->
            assert {what, later} == {what, []}
            assert {what, Enum.map(result.unresolved_entries, & &1.row)} == {what, [2]}
        end
      end

      assert Enum.all?(booked(), &(&1.security_id != stored.id))
    end

    # User story (#1203, Sprint 21 α9):
    # As the operator confirming a file whose later row matches a security an
    # earlier row creates,
    # I want the confirm to pass the apply's check of what I approved,
    # so that the preview never aborts the import it describes.
    test "a row matched onto a creation is approved as the catalog alone resolves it",
         %{portfolio: portfolio} do
      stored = security!(name: "Qux AG", isin: isin("XL", 9))

      file =
        file([
          buy(7, "Bar Holding", isin: isin("XL", 7)),
          buy(8, "Bar Holding"),
          buy(9, "Qux AG", isin: isin("XL", 9))
        ])

      plan = plan(file)

      assert Map.new(plan, fn {label, row} -> {label, row.approval} end) == %{
               isin("XL", 7) => :create,
               "Bar Holding" => :create,
               isin("XL", 9) => {:matched, stored.id}
             }

      approved = for {_label, row} <- plan, into: %{}, do: {row.key, row.approval}

      assert {{:ok, result}, %{bookings: 3, securities: 1}} =
               attempt_on(file, portfolio, approved_resolutions: approved)

      assert result.unresolved_entries == []
      assert [creation, creation, qux] = Enum.map(booked(), & &1.security_id)
      assert qux == stored.id
      assert creation != stored.id
    end
  end

  # A resolution as the preview shows it: `:create`, the rung and name it is
  # matched by, or the kind of conflict and the names it lies between.
  defp shown(%{status: :create}), do: :create
  defp shown(%{status: :matched} = row), do: {row.matched.tier, row.security.name}

  defp shown(%{status: :needs_decision} = row),
    do: {row.conflict.type, row.candidates |> Enum.map(& &1.name) |> Enum.sort()}
end
