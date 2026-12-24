defmodule Portfolixir.Imports.SecurityResolverTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport, only: [isin: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 2,
      category!: 2,
      create_security!: 1,
      put_targets!: 2,
      tree!: 1
    ]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.SecurityResolver
  alias Portfolixir.InvisibleText

  # The catalog in memory: each security by the fields it carries, the first
  # with id 1, in EUR unless it says otherwise.
  defp index(catalog) do
    numbered = Enum.with_index(catalog, 1)

    securities =
      for {fields, id} <- numbered do
        fields = Keyword.delete(fields, :former_isin)
        struct!(Security, Keyword.merge([id: id, currency_code: "EUR"], fields))
      end

    former = for {fields, id} <- numbered, isin = fields[:former_isin], into: %{}, do: {isin, id}
    SecurityResolver.index_from(securities, former)
  end

  # What a file says of a security, in EUR unless it says otherwise.
  defp ref(fields) do
    absent = %{isin: nil, wkn: nil, ticker: nil, name: nil, currency: "EUR"}
    SecurityResolver.normalize_ref(Map.merge(absent, Map.new(fields)))
  end

  defp outcome(ref, index) do
    case SecurityResolver.resolve(ref, index) do
      {:match, security, tier} -> {tier, security.id}
      {:conflict, found} -> {found.type, found.tier, Enum.map(found.candidates, & &1.id)}
      :create -> :create
    end
  end

  # Resolves each row, `{what it shows, catalog, reference, outcome}`, the
  # outcome as `outcome/2` writes it, and names every row that does not hold.
  defp assert_outcomes(rows) do
    wrong =
      for {row, catalog, fields, expected} <- rows,
          answer = outcome(ref(fields), index(catalog)),
          answer != expected,
          do: {row, answer, instead_of: expected}

    assert wrong == []
  end

  # A purchase of `security` on the file's row `row`.
  defp buy(row, security) do
    absent = %{isin: nil, wkn: nil, ticker: nil, name: nil, currency: "EUR"}

    %Entry{
      source_row: row,
      kind: "buy",
      date: ~D[2024-05-01],
      currency_code: "EUR",
      gross_amount: Decimal.new("10"),
      quantity: Decimal.new("1"),
      price: Decimal.new("10"),
      security: Map.merge(absent, Map.new(security)),
      pp_portfolio_name: "Depot",
      pp_account_name: "Cash"
    }
  end

  defp preview(entries), do: %Preview{format: :json, entries: entries}

  # User story:
  # As a local portfolio maintainer re-importing a PP export,
  # I want securities in the file resolved through the full ADR-0029 §2
  # identity ladder (ISIN with its former ones, WKN, ticker and currency,
  # name and currency),
  # so that renamed or partially identified securities match my existing
  # records deterministically instead of minting duplicates.
  #
  # Acceptance criteria:
  # - A tier applies only when its field is present on both sides; one
  #   without a candidate falls through, a unique candidate matches.
  # - Identifiers compare trimmed and in upper case, names trimmed and
  #   without the characters that render as nothing.
  # - A ticker or a name counts only in its currency; an entry without a
  #   currency skips both.
  describe "resolve/2" do
    test "the strongest identifier both sides carry finds the security" do
      other = [name: "Other AG", wkn: "ZZZ999"]
      dollars = [name: "Example AG", ticker_symbol: "EXA", currency_code: "USD"]
      coin = [name: "Bitcoin", ticker_symbol: "BTC"]

      assert_outcomes([
        {"an ISIN in lower case", [other, [name: "Example AG", isin: "DE0001234565"]],
         [isin: "de0001234565", name: "Renamed AG"], {:isin, 2}},
        {"a former ISIN, padded and in lower case",
         [other, [name: "Example AG", isin: "DE0007654329", former_isin: "DE0001234565"]],
         [isin: " de0001234565 ", name: "Renamed AG"], {:former_isin, 2}},
        {"a WKN in lower case", [other, [name: "Example AG", wkn: "ABC123"]],
         [wkn: "abc123", name: "Renamed AG"], {:wkn, 2}},
        {"a ticker, padded and in lower case",
         [other, [name: "Example AG", ticker_symbol: "EXA"]],
         [ticker: " exa ", name: "Renamed AG"], {:ticker, 2}},
        {"ticker and name in the stored currency", [dollars],
         [ticker: "EXA", name: "Example AG", currency: "USD"], {:ticker, 1}},
        {"ticker and name in another currency", [dollars, [name: "Example EUR AG"]],
         [ticker: "EXA", name: "Example AG"], :create},
        {"a name, padded", [other, [name: "Nameonly Corp"]], [name: " Nameonly Corp "],
         {:name, 2}},
        {"a name with characters that render as nothing", [[name: "Config AG"]],
         [name: "Config\u200B AG\u034F\u2060"], {:name, 1}},
        {"ticker and name without a currency", [coin],
         [ticker: "BTC", name: "Bitcoin", currency: nil], :create}
      ])
    end

    # User story:
    # As the operator whose JSON imports used to join the words of a name such
    # as "V + S AG" ("V+SAG"), and join a letter-spaced one still,
    # I want such a name and its joined form to be one name to the matching,
    # so that no import books on a second security.
    #
    # Acceptance criteria:
    # - Either form in the file finds a security stored under either form.
    # - Two securities stored under the two forms are an ambiguous name.
    # - A name whose words are not mostly one character long matches only as
    #   it is written.
    test "a name and its joined form are one name" do
      for {written, joined} <- [
            {"V + S AG", "V+SAG"},
            {"B & L Brandt & Lund AB", "B&LBrandt&LundAB"},
            {"V e n t i s c a S . A .", "VentiscaS.A."}
          ] do
        both = [[name: written], [name: joined]]

        assert_outcomes([
          {"#{joined} for #{written}", [[name: written]], [name: joined], {:name, 1}},
          {"#{written} for #{joined}", [[name: joined]], [name: written], {:name, 1}},
          {"#{written} beside both", both, [name: written], {:ambiguous, :name, [1, 2]}},
          {"#{joined} beside both", both, [name: joined], {:ambiguous, :name, [1, 2]}}
        ])
      end

      assert_outcomes([
        {"whole words", [[name: "Example Fund AG"]], [name: "ExampleFundAG"], :create},
        {"half its words", [[name: "U S Synthetic Corp"]], [name: "USSyntheticCorp"], :create}
      ])
    end

    # User story:
    # As a local portfolio maintainer,
    # I want an identifier two securities share put up for decision, never
    # settled by a pick or by a weaker identifier (ADR-0029 §2),
    # so that a wrong silent merge can never happen.
    test "an identifier two securities share is a decision between them" do
      share_classes = [
        [name: "Share Class A", wkn: "AMB001"],
        [name: "Share Class B", wkn: "AMB001", ticker_symbol: "SCB"]
      ]

      namesakes = [
        [name: "Duplicate Name AG", isin: "DE000DUPA005"],
        [name: "Duplicate Name AG", isin: "DE000DUPB003"]
      ]

      assert_outcomes([
        {"one WKN", share_classes, [wkn: "AMB001", name: "Ambiguous Fund"],
         {:ambiguous, :wkn, [1, 2]}},
        {"one WKN, and a ticker only one of them has", share_classes,
         [wkn: "AMB001", ticker: "SCB", name: "Ambiguous Fund"], {:ambiguous, :wkn, [1, 2]}},
        {"one name and currency", namesakes, [name: "Duplicate Name AG"],
         {:ambiguous, :name, [1, 2]}}
      ])
    end

    # User story:
    # As a local portfolio maintainer,
    # I want a match put up for decision when a stronger identifier of the
    # file disagrees with it, or a weaker one names another security
    # (ADR-0029 §2),
    # so that the ladder never turns a safe duplicate into a silent wrong
    # merge.
    #
    # Acceptance criteria:
    # - Only an identifier both sides carry can disagree.
    # - A former ISIN is not contradicted by the security's current one: that
    #   difference is the recorded change itself.
    test "an identifier that contradicts the match makes it a decision" do
      old = [name: "Paper A", isin: "DE000OLD0014", wkn: "WRG111", ticker_symbol: "PPA"]
      twin = [name: "Twin Fund", ticker_symbol: "TWNA"]

      assert_outcomes([
        {"the WKN's security has another ISIN", [old],
         [isin: "DE000NEW0011", wkn: "WRG111", name: "X"], {:identifier_veto, :wkn, [1]}},
        {"the ticker's security has another ISIN", [old],
         [isin: "DE000NEW0011", ticker: "PPA", name: "X"], {:identifier_veto, :ticker, [1]}},
        {"the ticker's security has another WKN", [old],
         [wkn: "BBB222", ticker: "PPA", name: "X"], {:identifier_veto, :ticker, [1]}},
        {"the name's security has another ISIN", [old], [isin: "DE000NEW0011", name: "Paper A"],
         {:identifier_veto, :name, [1]}},
        {"the name's security has another WKN", [old], [wkn: "BBB222", name: "Paper A"],
         {:identifier_veto, :name, [1]}},
        {"the name's security has another ticker", [twin], [ticker: "TWNB", name: "Twin Fund"],
         {:identifier_veto, :name, [1]}},
        {"the file has no ticker", [twin], [name: "Twin Fund"], {:name, 1}},
        {"only the file has a ticker", [[name: "Twin Fund"]], [ticker: "TWNB", name: "Twin Fund"],
         {:name, 1}},
        {"WKN and ticker name two securities",
         [[name: "Paper A", wkn: "CRS111"], [name: "Paper B", ticker_symbol: "CRSB"]],
         [wkn: "CRS111", ticker: "CRSB", name: "X"], {:cross_tier, :ticker, [1, 2]}},
        {"ISIN and WKN name two securities",
         [[name: "Paper A", isin: "DE0001234565"], [name: "Paper B", wkn: "CRS111"]],
         [isin: "DE0001234565", wkn: "CRS111", name: "X"], {:cross_tier, :wkn, [1, 2]}},
        {"ISIN and ticker name two securities",
         [[name: "Paper A", isin: "DE0001234565"], [name: "Paper B", ticker_symbol: "CRSB"]],
         [isin: "DE0001234565", ticker: "CRSB", name: "X"], {:cross_tier, :ticker, [1, 2]}},
        {"ISIN and name name two securities",
         [[name: "Paper A", isin: "DE0001234565"], [name: "Paper B"]],
         [isin: "DE0001234565", name: "Paper B"], {:cross_tier, :name, [1, 2]}},
        {"a former ISIN beside the current one",
         [[name: "Paper A", isin: "DE0007654329", former_isin: "DE0001234565"]],
         [isin: "DE0001234565", name: "X"], {:former_isin, 1}}
      ])
    end
  end

  describe "config_at_risk/2" do
    # User story:
    # As the operator whose securities carry strategy configuration,
    # I want a new security that resembles one of them flagged (ADR-0029 §2,
    # FR-7), a name that only looks like the stored one included,
    # so that no import strands my categories or position targets on a
    # duplicate I did not notice.
    #
    # Acceptance criteria:
    # - The same name or ticker in another currency resembles it; so does a
    #   name with invisible characters, lookalike letters or another case, and
    #   a name in the joined form an earlier import stored.
    # - Only a security with a category or a position target (ADR-0030) is
    #   flagged, and the flag says which it has.
    test "a new security that resembles a configured one is flagged with what it has" do
      assigned = %{assignments?: true, position_targets?: false}
      targeted = %{assignments?: false, position_targets?: true}
      plain = %{assignments?: false, position_targets?: false}

      rows = [
        {"the name, a category", [name: "Config AG"], assigned, [name: "Config AG"], [assigned]},
        {"the name, a position target", [name: "Config AG"], targeted, [name: "Config AG"],
         [targeted]},
        {"the name, no configuration", [name: "Config AG"], plain, [name: "Config AG"], []},
        {"another name", [name: "Config AG"], assigned, [name: "Other AG"], []},
        {"the ticker", [name: "Config AG", ticker_symbol: "CFG"], assigned,
         [name: "Renamed AG", ticker: "CFG"], [assigned]},
        {"a zero-width space inside", [name: "Config AG"], assigned, [name: "Config\u200B AG"],
         [assigned]},
        {"a Cyrillic capital Es", [name: "Config AG"], assigned, [name: "\u0421onfig AG"],
         [assigned]},
        {"a Cyrillic o and a no-break space", [name: "Config AG"], assigned,
         [name: "C\u043Enfig\u00A0AG"], [assigned]},
        {"capitals", [name: "Config AG"], assigned, [name: "CONFIG AG"], [assigned]},
        {"the written form of a joined name", [name: "V+SAG"], assigned, [name: "V + S AG"],
         [assigned]},
        {"the joined form of a written name", [name: "B & L Brandt & Lund AB"], assigned,
         [name: "b&lbrandt&lundab"], [assigned]}
      ]

      wrong =
        for {row, stored, has, fields, expected} <- rows,
            index = %{
              index([[{:currency_code, "USD"} | stored]])
              | assignment_ids: MapSet.new(if(has.assignments?, do: [1], else: [])),
                position_target_ids: MapSet.new(if(has.position_targets?, do: [1], else: []))
            },
            flagged = SecurityResolver.config_at_risk(ref(fields), index),
            answer = {outcome(ref(fields), index), Enum.map(flagged, &Map.delete(&1, :security))},
            answer != {:create, expected} or Enum.any?(flagged, &(&1.security.id != 1)),
            do: {row, answer, instead_of: {:create, expected}}

      assert wrong == []
    end

    # User story (security review 2026-10-12, H12):
    # As the operator importing a file that names my configured security,
    # I want a name that differs from it only by characters that render as
    # nothing read as that name,
    # so that an import never books onto a twin I cannot tell apart.
    #
    # Acceptance criteria:
    # - Every character the text rule refuses as invisible, variation
    #   selectors among them, leaves nothing in the skeleton, and each Hangul
    #   filler the space it renders as.
    test "a name's skeleton has no character that renders as nothing, a Hangul filler as a space" do
      hangul_fillers = [0x115F, 0x1160, 0x3164, 0xFFA0]

      # Inside the name, where a blank left behind shows, and at its end.
      differing =
        for code_point <- InvisibleText.refused(),
            unseen = <<code_point::utf8>>,
            shown = if(code_point in hangul_fillers, do: " ", else: ""),
            SecurityResolver.skeleton("Config" <> unseen <> "AG" <> unseen) !=
              SecurityResolver.skeleton("Config" <> shown <> "AG"),
            do: "U+" <> Integer.to_string(code_point, 16)

      assert differing == []
    end
  end

  # User story:
  # As a local portfolio maintainer reviewing an import,
  # I want each security the file names classified once, as matched, new, a
  # decision or configuration at risk, under a key of its own,
  # so that the preview can hold the import until I decided.
  describe "resolution_plan/2" do
    # Acceptance criteria:
    # - The plan carries one row per distinct reference, with the file rows
    #   that carry it; a security without a currency is read in its booking's.
    # - The status is the ladder's outcome, the key is safe in a form field.
    test "one row per security the file names, with its status, rows and key" do
      catalog = [
        [name: "Matched AG", isin: "DE000MTCH001"],
        [name: "Amb AG", wkn: "AMB001"],
        [name: "Amb 2 AG", wkn: "AMB001"]
      ]

      file =
        preview([
          buy(1, isin: "DE000MTCH001", name: "Matched AG"),
          buy(2, wkn: "AMB001", name: "Amb AG"),
          buy(3, name: "Brand New"),
          buy(4, name: "Brand New", currency: nil)
        ])

      assert [decision, new, matched] = SecurityResolver.resolution_plan(file, index(catalog))

      assert %{status: :needs_decision, rows: [2]} = decision
      assert Enum.map(decision.candidates, & &1.id) == [2, 3]
      assert %{status: :create, rows: [3, 4]} = new
      assert %{status: :matched, rows: [1], matched: %{security_id: 1, tier: :isin}} = matched

      for row <- [decision, new, matched], do: assert(row.key =~ ~r/^[a-f0-9]+$/)
    end

    # User story (2026-07-29, issue #609):
    # As a maintainer importing an export in which a security was renamed,
    # I want the matched row to say the file calls it something else,
    # so that a rename is visible even though matching never changes stored
    # master data (ADR-0029 §2). Case and spacing are no rename.
    test "a matched row carries the file's name when it is another one" do
      stored = index([[name: "Stored AG", isin: "DE000RENAME9"]])

      for {in_file, differs} <- [{"Renamed AG", "Renamed AG"}, {"  stored   ag ", nil}] do
        file = preview([buy(1, isin: "DE000RENAME9", name: in_file)])
        assert [row] = SecurityResolver.resolution_plan(file, stored)
        assert {row.status, row.name_differs} == {:matched, differs}
      end
    end

    # User story (E25 S5, F36):
    # As an operator deciding each security of an export in the preview,
    # I want two different references to be two decisions, and one key for two
    # references to be a decision nobody can make,
    # so that a decision for one never applies to the other.
    #
    # Acceptance criteria:
    # - References whose fields join to one string, with the separator or
    #   without, get keys of their own; an absent field is not a hyphen.
    # - unique_keys/2 answers the keyed references, or the key a function
    #   gives two of them; the plan marks both as a key collision.
    test "references that differ have keys that differ, and one key for two is refused" do
      refs =
        for fields <- [
              [ticker: "A|B", name: "C"],
              [ticker: "A", name: "B|C"],
              [ticker: "AB", name: "C"],
              [ticker: "A", name: "BC"],
              [ticker: "-", name: "BC"],
              [name: "BC"]
            ],
            do: ref(fields)

      assert {:ok, keyed} = SecurityResolver.unique_keys(refs)
      assert Enum.map(keyed, &elem(&1, 1)) == refs
      assert keyed |> Enum.uniq_by(&elem(&1, 0)) |> length() == length(refs)

      one_key = fn _ref -> "0000" end

      assert SecurityResolver.unique_keys(refs, one_key) ==
               {:error, {:security_key_collision, "0000"}}

      file = preview([buy(1, ticker: "A", name: "One"), buy(2, ticker: "B", name: "Two")])

      assert [
               %{status: :needs_decision, conflict: %{type: :key_collision}},
               %{status: :needs_decision, conflict: %{type: :key_collision}}
             ] = SecurityResolver.resolution_plan(file, index([]), one_key)
    end
  end

  # User story (ADR-0029 §4, FR-7; issue #607):
  # As a maintainer importing a file,
  # I want the configured securities a full re-export no longer names listed
  # before I apply it, and the list quiet for a small file,
  # so that the one renamed security is not buried under every other
  # configured security of the portfolio.
  describe "unmatched_config_securities/2 and its scope" do
    # The preview reads configuration and bookings as they are stored.
    test "the configured, booked securities a stored catalog's file leaves out are listed" do
      world = base_world()

      security = fn n, name -> create_security!(name: name, isin: isin("XV", n), ticker: nil) end
      [targeted, filed, named, watched] = Enum.map(1..4, &security.(&1, "Resolver #{&1} AG"))
      plain = security.(5, "Resolver 5 AG")

      category = category!(tree!("Strategy"), "Core")
      for one <- [targeted, filed, named, watched], do: assign!(one, category)
      put_targets!(world, [{category, targeted, "0.5"}])
      for one <- [targeted, filed, named, plain], do: buy!(world, one)

      file = preview([buy(1, isin: named.isin, name: named.name)])
      answer = Imports.resolve_securities(file)

      assert [%{status: :matched, matched: %{security_id: matched_id, tier: :isin}}] =
               answer.resolutions

      assert matched_id == named.id

      # Neither the matched one, nor the one never booked, nor the one
      # without configuration.
      assert answer.unmatched_config_scope == :full_export

      assert Enum.map(answer.unmatched_config, &%{&1 | security: &1.security.id}) == [
               %{security: targeted.id, assignments?: true, position_targets?: true},
               %{security: filed.id, assignments?: true, position_targets?: false}
             ]
    end

    # Acceptance criteria:
    # - A file that names at least half of the booked securities is a full
    #   re-export and lists every configured one it leaves out.
    # - A smaller file does so up to five of them; past that it is judged
    #   incremental, says so, and lists none.
    test "a file is a full re-export by what it names, or by how few it leaves out" do
      rows = [
        # what it shows, booked, configured of them, named by the file
        {"half of the booked ones named, six left out", 12, 12, 6, :full_export, 7..12},
        {"fewer than half named, six left out", 13, 12, 6, :incremental, []},
        {"one named, five left out", 12, 6, 1, :full_export, 2..6},
        {"one named, six left out", 12, 7, 1, :incremental, []}
      ]

      wrong =
        for {row, booked, configured, named, scope, listed} <- rows,
            catalog = for(n <- 1..booked, do: [name: "Paper #{n + 100}", isin: isin("XV", n)]),
            index = %{
              index(catalog)
              | assignment_ids: MapSet.new(1..configured),
                transacted_ids: MapSet.new(1..booked)
            },
            file = preview(for(n <- 1..named, do: buy(n, isin: isin("XV", n), name: "X"))),
            plan = SecurityResolver.resolution_plan(file, index),
            answer = {
              SecurityResolver.unmatched_config_scope(plan, index),
              plan
              |> SecurityResolver.unmatched_config_securities(index)
              |> Enum.map(& &1.security.id)
            },
            answer != {scope, Enum.to_list(listed)},
            do: {row, answer, instead_of: {scope, listed}}

      assert wrong == []
    end

    # The preview already shows such a security, as a candidate or a warning.
    test "a security the preview puts up for decision is not listed as left out" do
      index = %{
        index([[name: "Config AG", isin: "DE000OLD0014", wkn: "WRG111", currency_code: "USD"]])
        | assignment_ids: MapSet.new([1]),
          transacted_ids: MapSet.new([1])
      }

      for {fields, status} <- [
            {[isin: "DE000NEW0011", wkn: "WRG111", name: "X"], :needs_decision},
            {[name: "Config AG"], :config_at_risk}
          ] do
        plan = SecurityResolver.resolution_plan(preview([buy(1, fields)]), index)
        assert [%{status: ^status}] = plan
        assert SecurityResolver.unmatched_config_securities(plan, index) == [], "#{status}"
      end
    end
  end

  # User story (#923; board 09 ③, ADR-0050 §3):
  # As the operator re-importing a file whose bookings of a security are all
  # imported already,
  # I want that security's decision row to need no decision,
  # so that a choice the apply would never use does not hold the import.
  #
  # Acceptance criteria:
  # - A decision or a configuration at risk needs none when every row of its
  #   key is one the apply skips before it resolves a security: a hash hit, a
  #   retired one, or a line that is never imported (a zero amount).
  # - It needs one when any row is new, imported only by its economics or an
  #   internal transfer, when no row is counted, and when a row sits on a
  #   layer the rule does not know.
  # - A key collision always needs one; a match or a plain creation never.
  describe "decision_needed?/2" do
    test "a decision is needed unless every row is skipped before the security matters" do
      ambiguous = %{status: :needs_decision, conflict: %{type: :ambiguous}}
      at_risk = %{status: :config_at_risk, conflict: nil}
      collision = %{status: :needs_decision, conflict: %{type: :key_collision}}
      settled = for status <- [:matched, :create], do: %{status: status, conflict: nil}

      none = %{hash: 0, retired: 0, unimportable: 0, economics: 0, internal_transfer: 0, new: 0}
      skipped = %{none | hash: 2, retired: 1}
      both = [ambiguous, at_risk]

      rows = [
        {"hash hits and a retired one", both, skipped, false},
        {"a retired one alone", both, %{none | retired: 1}, false},
        {"a zero amount beside them", both, %{skipped | unimportable: 1}, false},
        {"one new row beside them", both, %{skipped | new: 1}, true},
        {"one row held by its economics", both, %{skipped | economics: 1}, true},
        {"one internal transfer", both, %{skipped | internal_transfer: 1}, true},
        {"one row on a layer added later", both, Map.put(skipped, :added_later, 1), true},
        {"no counted row", both, none, true},
        {"one key for two securities", [collision], skipped, true},
        {"new rows of a match or a creation", settled, %{skipped | new: 3}, false}
      ]

      wrong =
        for {row, resolutions, counts, needed} <- rows,
            resolution <- resolutions,
            SecurityResolver.decision_needed?(resolution, counts) != needed,
            do: {row, resolution.status}

      assert wrong == []
    end
  end
end
