defmodule Portfolixir.KnowledgeTest do
  # ADR-0044: the security research log as an append-only table (ADR-0036, risk
  # tier). That no stored row changes is pinned in
  # test/portfolixir/journal/append_only_test.exs (unboxed, real commits), that
  # no route changes one in the API's notes test.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [atom?: 1]

  import Portfolixir.StoredRows,
    only: [overwrite!: 2, store_past_changeset!: 1, under_actor!: 1]

  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 2, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.SecurityNote

  @today ~D[2026-08-01]

  setup do
    %{security: create_security!(name: "Knowledge Co.", ticker: nil)}
  end

  defp entry(security, attrs) do
    Map.merge(
      %{
        security_id: security.id,
        author: "agent",
        kind: "evidence",
        body: "a dated finding",
        source_quality: "primary",
        as_of: @today
      },
      Map.new(attrs)
    )
  end

  defp append(security, attrs),
    do: Knowledge.append_note(Actor.owner_ui(), entry(security, attrs), today: @today)

  defp append!(security, attrs) do
    {:ok, note} = append(security, attrs)
    note
  end

  defp refusal(security, attrs) do
    assert {:error, changeset} = append(security, attrs)
    errors_on(changeset)
  end

  defp bodies(notes), do: Enum.map(notes, & &1.body)

  # User story (ADR-0044 §§1-2, §5):
  # As the operating agent recording what I learned about a security,
  # I want to append a dated, sourced, typed entry to that security's research
  # log,
  # so that the next run starts from a record instead of from nothing, and
  # the write is attributed in the audit journal like every other write.
  test "an entry is stored typed, dated and sourced, and its write is journaled",
       %{security: security} do
    # With text keys, as the API hands an entry over.
    attrs =
      security
      |> entry(
        body: "Q2 report: margin guidance confirmed.",
        source_url: "https://example.invalid/ir/q2",
        as_of: ~D[2026-07-31]
      )
      |> Map.new(fn {field, value} -> {"#{field}", value} end)

    assert {:ok, %SecurityNote{} = note} =
             Knowledge.append_note(Actor.api_token_rw("agent-token"), attrs, today: @today)

    assert %{
             kind: :evidence,
             author: :agent,
             source_quality: :primary,
             source_url: "https://example.invalid/ir/q2",
             as_of: ~D[2026-07-31],
             machine_generated: false,
             inserted_at: %NaiveDateTime{}
           } = note

    assert Knowledge.get_note(note.id).body == "Q2 report: margin guidance confirmed."

    assert [entry] = Journal.list_entries(resource_type: "security_note")

    assert {entry.operation, entry.actor_type, entry.actor_label, entry.resource_id} ==
             {:create, :api_token_rw, "agent-token", "#{note.id}"}

    assert entry.after["kind"] == "evidence"
  end

  # User story (ADR-0044 §2; #891, F44):
  # As the operator keeping a log that is never edited,
  # I want an entry refused on the field that is missing, unknown or out of
  # place,
  # so that a slip never becomes a permanent row, nor a new atom.
  test "an entry that leaves out or misstates a field is refused on it", %{security: security} do
    thesis_only = ["is only recorded on a thesis entry"]

    for {name, attrs, errors} <- [
          {"texts outside the closed sets",
           [author: "someone_else_entirely_zz", kind: "rumour_zz", source_quality: "guess_zz"],
           %{author: ["is invalid"], kind: ["is invalid"], source_quality: ["is invalid"]}},
          {"an atom outside its set, a number", [author: :nobody, kind: 42],
           %{author: ["is invalid"], kind: ["is invalid"]}},
          {"numbers for texts", [body: 42, source_url: 42],
           %{body: ["is invalid"], source_url: ["is invalid"]}},
          {"blanks", [body: "   ", source_quality: ""],
           %{body: ["can't be blank"], source_quality: ["can't be blank"]}},
          {"no quality and no day", [source_quality: nil, as_of: nil],
           %{source_quality: ["can't be blank"], as_of: ["can't be blank"]}},
          {"a day after today", [as_of: ~D[2026-08-02]], %{as_of: ["must not be in the future"]}},
          {"a retraction of nothing", [kind: "retraction"],
           %{supersedes_id: ["a retraction must supersede an entry"]}},
          {"a thesis's fields on evidence",
           [conviction: "high", invalidation_condition: "margin", time_stop: ~D[2027-01-01]],
           %{conviction: thesis_only, invalidation_condition: thesis_only, time_stop: thesis_only}}
        ] do
      # A field left out, not one sent as null.
      attrs = security |> entry(attrs) |> Map.reject(fn {_field, value} -> is_nil(value) end)
      assert {:error, changeset} = Knowledge.append_note(Actor.owner_ui(), attrs, today: @today)
      assert {name, errors_on(changeset)} == {name, errors}
    end

    for text <- ~w(someone_else_entirely_zz rumour_zz guess_zz), do: refute(atom?(text), text)
    assert Knowledge.count_notes() == 0
  end

  # User story (ADR-0044 §2, §6; #841, ADR-0056 E2 for the length):
  # As the operator opening an entry's source from the log,
  # I want only a web address stored as its link,
  # so that a click never runs a script or leads to another host than shown.
  #
  # Acceptance criteria:
  # - Only http and https, and no backslash, which a browser reads as `/` and
  #   RFC 3986 does not (Sprint 29's closing act, F2).
  # - The column's 2,048 characters are code points, not graphemes.
  # - An entry a machine extracted is a proposal and names its source (§4).
  test "an entry's source link is a web address the column holds", %{security: security} do
    link = fn length -> String.pad_trailing("https://example.invalid/?q=", length, "a") end
    # 2,048 characters as a reader counts them, 4,078 as the column does.
    accents = "https://x.invalid/" <> String.duplicate("e\u0301", 2030)

    for {name, attrs, message} <- [
          {"a script", [source_url: "javascript:alert(1)"], "must be an http(s) URL"},
          {"data", [source_url: "data:text/html,x"], "must be an http(s) URL"},
          {"another scheme", [source_url: "ftp://x"], "must be an http(s) URL"},
          {"no address", [source_url: "not a url"], "must be an http(s) URL"},
          {"a backslash", [source_url: "https://attacker.example\\@ir.example/report"],
           "must be an http(s) URL"},
          {"2,049 characters", [source_url: link.(2049)], "should be at most 2048 character(s)"},
          {"accents", [source_url: accents], "should be at most 2048 character(s)"},
          {"none on an extracted entry", [machine_generated: true],
           "is required for a machine-generated entry"}
        ] do
      assert {name, refusal(security, attrs)} == {name, %{source_url: [message]}}
    end

    for {given, stored} <- [
          {"HTTPS://example.invalid/ir?q=1", "HTTPS://example.invalid/ir?q=1"},
          {link.(2048), link.(2048)},
          {"   ", nil}
        ] do
      assert append!(security, source_url: given).source_url == stored
    end

    assert append!(security, source_url: link.(40), machine_generated: true).machine_generated
  end

  # User story (ADR-0044 §2):
  # As the code that builds an entry inside the app,
  # I want a closed value taken as an atom, a text trimmed, and what a thesis
  # says about the future accepted,
  # so that the log reads the same whoever wrote it.
  test "a thesis is stored trimmed, its block and its time stop ahead of today",
       %{security: security} do
    note =
      append!(security,
        author: :operator,
        kind: :thesis,
        body: "  trimmed thesis  ",
        source_quality: :awareness,
        conviction: :low,
        invalidation_condition: "   ",
        valid_until: ~D[2027-12-31],
        time_stop: ~D[2028-06-30]
      )

    assert %{
             author: :operator,
             kind: :thesis,
             body: "trimmed thesis",
             source_quality: :awareness,
             conviction: :low,
             invalidation_condition: nil,
             as_of: @today,
             valid_until: ~D[2027-12-31],
             time_stop: ~D[2028-06-30]
           } = note
  end

  # What the API's contract and the MCP tools' schemas name.
  test "the closed sets are these words" do
    assert SecurityNote.kinds() ==
             ~w(thesis evidence invalidation_check event_result risk retraction decision)

    assert SecurityNote.source_qualities() == ~w(primary secondary_multi awareness unverified)
    assert SecurityNote.authors() == ~w(operator agent local_model)
    assert SecurityNote.convictions() == ~w(low medium high)
    assert SecurityNote.marker_kinds() == ~w(evidence event_result)

    assert SecurityNote.event_types() ==
             ~w(earnings guidance capital_measure legal m_and_a product regulatory macro)
  end

  # User story (ADR-0044, amendment of 2026-11-06; Sprint 28, N5):
  # As the operator who wants a kept news item drawn on the security's chart
  # with a short headline, coloured by how it reads for the security,
  # I want an evidence or event_result entry to carry a headline, an event
  # type and a tone, stated once by its writer,
  # so that the chart has something short to show and nothing about an entry
  # changes after it was written.
  describe "headline, event_type and tone" do
    test "evidence and an event_result store all three, an entry without them none",
         %{security: security} do
      headline = String.duplicate("x", 80)

      for {kind, attrs, stored} <- [
            {"evidence", [headline: headline, event_type: "earnings", tone: 1],
             {headline, :earnings, 1}},
            {"event_result", [headline: " Merger closed ", event_type: "m_and_a", tone: -1],
             {"Merger closed", :m_and_a, -1}},
            {"evidence", [tone: 0], {nil, nil, 0}},
            {"evidence", [], {nil, nil, nil}}
          ] do
        note = append!(security, [kind: kind] ++ attrs)
        assert {note.headline, note.event_type, note.tone} == stored
      end
    end

    # A headline is one visible line of at most 80 characters (ADR-0054 §4).
    test "each is refused on another kind of entry and outside its values",
         %{security: security} do
      misplaced = ["is only recorded on an evidence or event_result entry"]
      all = [headline: "A headline", event_type: "legal", tone: 0]

      for kind <- ~w(thesis risk decision invalidation_check) do
        assert {kind, refusal(security, [kind: kind] ++ all)} ==
                 {kind, %{headline: misplaced, event_type: misplaced, tone: misplaced}}
      end

      for {field, value, message} <- [
            {:headline, String.duplicate("x", 81), "should be at most 80 character(s)"},
            {:headline, "two\nlines", "must not contain control characters or line breaks"},
            {:headline, "a line\u2028separator",
             "must not contain control characters or line breaks"},
            {:headline, "a paragraph\u2029separator",
             "must not contain control characters or line breaks"},
            {:headline, "zero\u200Bwidth",
             "must not contain invisible characters (U+200B); retype the text without them"},
            {:event_type, "noise", "is invalid"},
            {:event_type, "not_an_event_type_atom_n5", "is invalid"},
            {:tone, 2, "must be -1, 0 or 1"},
            {:tone, -2, "must be -1, 0 or 1"},
            {:tone, "up", "is invalid"}
          ] do
        assert {value, refusal(security, [{field, value}])} == {value, %{field => [message]}}
      end

      refute atom?("not_an_event_type_atom_n5")
    end

    test "the database refuses each rule too", %{security: security} do
      for {check, kind, column, value} <- [
            {"marker_kind", "thesis", "headline", "A headline"},
            {"headline_length", "evidence", "headline", String.duplicate("x", 81)},
            {"event_type", "evidence", "event_type", "noise"},
            {"tone", "evidence", "tone", 2}
          ] do
        assert_raise Postgrex.Error, ~r/security_notes_#{check}_check/, fn ->
          under_actor!(fn ->
            Repo.query!(
              "INSERT INTO security_notes (security_id, author, kind, body, source_quality, " <>
                "as_of, inserted_at, #{column}) VALUES ($1, 'agent', $2, 'b', 'primary', " <>
                "'2026-07-01', now(), $3)",
              [security.id, kind, value]
            )
          end)
        end
      end
    end
  end

  # User story (ADR-0044 §3, the load-bearing clause):
  # As the operating agent who found a premise refuted on the primary source,
  # I want to withdraw the earlier finding by appending a retraction that
  # supersedes it and carries the reason,
  # so that both stay readable and the next run sees the retraction first, and
  # the fourth investigation of a settled premise never happens.
  #
  # Acceptance criteria:
  # - The superseded entry stays in the list, marked with what superseded it.
  # - A retraction must supersede an earlier entry of the same security.
  test "a retraction supersedes an earlier entry of its security; both stay readable",
       %{security: security} do
    finding = append!(security, body: "supplier dispute will hit Q3", as_of: ~D[2026-07-10])

    retraction =
      append!(security,
        kind: "retraction",
        body: "Checked the 10-Q: no dispute disclosed. Withdrawn.",
        supersedes_id: finding.id
      )

    assert security.id
           |> Knowledge.list_notes()
           |> Enum.map(&{&1.id, &1.superseded_by_ids}) ==
             [{retraction.id, []}, {finding.id, [retraction.id]}]

    other = create_security!(name: "Other Co.", ticker: nil)

    assert refusal(other, supersedes_id: finding.id) ==
             %{supersedes_id: ["must reference an entry of the same security"]}
  end

  # User story (ADR-0044 §7, the four reads are the acceptance criteria):
  # As the operating agent starting a research run,
  # I want the log of one security newest first, the held positions with no
  # entry for N days, the entries that still need corroboration, and the
  # dated blocks expiring within N days,
  # so that review hygiene is a query, not a re-read of old conversations.
  describe "the four reads" do
    test "a security's log is newest first by its day, then by the time it was written",
         %{security: security} do
      for {body, as_of, written} <- [
            {"earlier day", ~D[2026-06-01], ~N[2026-07-05 12:00:00]},
            {"latest day, written last", ~D[2026-07-01], ~N[2026-07-03 10:00:00]},
            {"latest day, written first", ~D[2026-07-01], ~N[2026-07-03 09:00:00]},
            {"latest day, same second", ~D[2026-07-01], ~N[2026-07-03 09:00:00]},
            {"day between", ~D[2026-06-15], ~N[2026-07-04 12:00:00]}
          ] do
        store_past_changeset!(%SecurityNote{
          security_id: security.id,
          author: :agent,
          kind: :evidence,
          body: body,
          source_quality: :primary,
          as_of: as_of,
          inserted_at: written
        })
      end

      append!(create_security!(name: "Other Co.", ticker: nil), %{})

      assert bodies(Knowledge.list_notes(security.id)) == [
               "latest day, written last",
               "latest day, same second",
               "latest day, written first",
               "day between",
               "earlier day"
             ]
    end

    # An entry stored with a day ahead of its writing, before that was refused
    # (#891, F44), counts as a review on the day after it was written: it cannot
    # keep a held position off the list for years.
    test "held positions without an entry in the window are named with their last one's age" do
      world = base_world()
      today = ~D[2026-09-03]

      [never, ahead, stale, at_edge, fresh, unheld] =
        for name <- ~w(Never Ahead Stale Edge Fresh Unheld),
            do: create_security!(name: name, ticker: nil)

      for security <- [never, ahead, stale, at_edge, fresh], do: buy!(world, security)

      for {security, days_ago} <- [
            {stale, 400},
            {stale, 91},
            {at_edge, 90},
            {fresh, 34},
            {unheld, 400}
          ],
          do: append!(security, as_of: Date.add(today, -days_ago))

      store_past_changeset!(%SecurityNote{
        security_id: ahead.id,
        author: :operator,
        kind: :thesis,
        body: "dated ahead",
        source_quality: :primary,
        as_of: ~D[2099-01-01],
        inserted_at: ~N[2026-03-10 10:00:00]
      })

      assert [days: 90, today: today]
             |> Knowledge.unreviewed_positions()
             |> Enum.map(&{&1.security.name, &1.last_entry_as_of, &1.days_since_last_entry}) == [
               {"Never", nil, nil},
               {"Ahead", ~D[2026-03-11], 176},
               {"Stale", Date.add(today, -91), 91}
             ]

      assert %{last_reviewed_at: ~D[2026-03-11], as_of: ~D[2099-01-01]} =
               Knowledge.thesis_state(ahead.id)
    end

    # #1356: rewritten from the last to the first, the rows lie in descending
    # id, so only an order that names the id answers them ascending.
    test "held positions of one name come in the order of their ids, under any limit" do
      world = base_world()
      tied = for _n <- 1..4, do: create_security!(name: "Tied Co.", ticker: nil)
      for security <- tied, do: buy!(world, security)
      for security <- Enum.reverse(tied), do: overwrite!(security, note: "rewritten")
      ids = Enum.map(tied, & &1.id)

      for limit <- [nil, 1, 2, 3, 4] do
        rows = Knowledge.unreviewed_positions(limit: limit)
        assert {limit, Enum.map(rows, & &1.security.id)} == {limit, Enum.take(ids, limit || 4)}
      end
    end

    test "entries not from a primary source are listed, superseded ones on request",
         %{security: security} do
      append!(security, body: "read in the filing")
      append!(security, body: "heard at a conference", source_quality: "awareness")

      doubted =
        append!(security,
          body: "later confirmed",
          source_quality: "unverified",
          as_of: ~D[2026-07-01]
        )

      append!(security, body: "confirmed", supersedes_id: doubted.id)
      other = create_security!(name: "Other Co.", ticker: nil)

      append!(other,
        body: "of another",
        source_quality: "secondary_multi",
        as_of: ~D[2026-06-01]
      )

      for {options, listed} <- [
            {[], ["heard at a conference", "of another"]},
            {[include_superseded: true],
             ["heard at a conference", "later confirmed", "of another"]},
            {[security_id: security.id], ["heard at a conference"]},
            {[security_id: other.id], ["of another"]}
          ] do
        assert {options, bodies(Knowledge.uncorroborated_notes(options))} == {options, listed}
      end
    end

    test "blocks that end within the window are listed, the soonest first",
         %{security: security} do
      [_, _, _, _, _, lifted] =
        for days <- [5, 7, 0, 8, -1, 3],
            do: append!(security, kind: "decision", valid_until: Date.add(@today, days))

      append!(security, kind: "decision", body: "block lifted", supersedes_id: lifted.id)

      other = create_security!(name: "Other Co.", ticker: nil)
      append!(other, kind: "decision", valid_until: Date.add(@today, 6))

      for {options, days_left} <- [{[], [0, 5, 6, 7]}, {[security_id: security.id], [0, 5, 7]}] do
        rows = Knowledge.expiring_notes([days: 7, today: @today] ++ options)
        assert Enum.map(rows, & &1.days_until_expiry) == days_left
      end
    end
  end
end
