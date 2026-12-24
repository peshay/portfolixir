defmodule PortfolixirWeb.SecuritiesResearchTabTest do
  # The Research tab of a security (ADR-0044 §6, ADR-0056 D6, D8 and E2):
  # the thesis state, the log as the agent reads it and the form that
  # appends to it. How a link's domain is read is link_domain_test.exs; the
  # pins the entries draw are security_note_markers_test.exs. Every name,
  # host and finding is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers

  import PortfolixirWeb.PreferenceCookieHelpers,
    only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Input.Text
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.SecurityNote
  alias PortfolixirWeb.Format

  @form "#research-entry-form"
  @errors ".research-entry-form__errors li"
  @marker_fields ~w(headline event_type tone)
  @long_link "https://news.aggregator.example/articles/redirect?" <>
               String.duplicate("token=abcdef0123456789&", 20) <> "end=1"

  defp security!, do: create_security!(name: "Timeline Co.", ticker: "TMLN")

  defp append!(security, attrs, opts \\ []) do
    base = %{
      security_id: security.id,
      author: "agent",
      kind: "evidence",
      body: "Synthetic finding.",
      source_quality: "primary",
      as_of: ~D[2026-08-01]
    }

    {:ok, note} = Knowledge.append_note(Actor.owner_ui(), Map.merge(base, attrs), opts)
    note
  end

  defp research(conn, security), do: open(conn, "/securities/#{security.id}?tab=research")

  defp thesis(view), do: text(view, ~s([data-role="thesis-state"]))

  defp entry(view, note), do: node!(view, "#research-entry-#{note.id}")

  defp api_notes(security), do: api_data("/api/v1/securities/#{security.id}/notes")["entries"]

  # What each control of the form holds, as the operator sees it: a select
  # without a selected option shows its first.
  defp controls(view) do
    for control <- view |> node!(@form) |> Floki.find("[name]"), into: %{} do
      [name] = Floki.attribute(control, "name")
      [_whole, field] = Regex.run(~r/^note\[(\w+)\]$/, name)
      {field, held(control)}
    end
  end

  defp held({"select", _attrs, _options} = select) do
    options = Floki.find(select, "option[selected]") ++ Floki.find(select, "option")
    options |> hd() |> Floki.attribute("value") |> hd()
  end

  defp held({"textarea", _attrs, _text} = area), do: area |> Floki.text() |> String.trim()
  defp held(input), do: input |> Floki.attribute("value") |> List.first("")

  defp marked(view) do
    view |> node!(@form) |> Floki.find("[aria-invalid='true']") |> Floki.attribute("name")
  end

  # An entry of the form with a value of its own in every control: none is
  # the one an untouched form shows.
  defp typed(superseded) do
    %{
      "kind" => "event_result",
      "source_quality" => "unverified",
      "as_of" => "2026-09-01",
      "supersedes_id" => "#{superseded.id}",
      "headline" => "Order book doubled",
      "event_type" => "earnings",
      "tone" => "0",
      "body" => "The order book doubled in a quarter.",
      "source_url" => "https://ir.example/q3",
      "valid_until" => "2030-01-31"
    }
  end

  # User story (ADR-0044 §6, issue #751):
  # As a local portfolio maintainer opening a security,
  # I want a Research tab on the detail pane showing the derived thesis state
  # on top and the log newest first — kind and source quality visible,
  # superseded entries shown as superseded, retractions legible as such,
  # so that what the agent believed, and when it was wrong, is readable on
  # the same screen as the position.
  #
  # Acceptance criteria:
  # - ?tab=research selects the tab.
  # - The thesis-state block states the status, the thesis' fields and the
  #   entry it derives from.
  # - Entries render newest first with kind, source quality, as_of and
  #   author; a superseded entry stays in the list marked superseded; a
  #   retraction is marked as retracting its target.
  # - Nothing on the surface edits or removes an entry.
  test "the thesis state and the timeline, superseded and retracted legible", %{conn: conn} do
    security = security!()

    thesis =
      append!(security, %{
        kind: "thesis",
        body: "Pricing power holds through 2027.",
        conviction: "high",
        invalidation_condition: "gross margin below 40% for two quarters",
        time_stop: ~D[2027-06-30],
        as_of: ~D[2026-06-01]
      })

    rumour =
      append!(security, %{
        body: "Supplier dispute will hit Q3.",
        source_quality: "awareness",
        as_of: ~D[2026-07-10]
      })

    retraction =
      append!(security, %{
        kind: "retraction",
        body: "Checked the 10-Q: no dispute disclosed. Withdrawn.",
        supersedes_id: rumour.id,
        as_of: ~D[2026-08-02]
      })

    view = research(conn, security)

    assert has_element?(
             view,
             "#detail-pane-tabs button[phx-value-tab='research'][aria-selected='true']"
           )

    state = thesis(view)
    assert state =~ "Intact"
    assert state =~ "Pricing power holds through 2027."
    assert state =~ "Conviction High"
    assert state =~ "gross margin below 40% for two quarters"
    assert state =~ "Time stop 2027-06-30"
    assert state =~ "Derived from ##{thesis.id}"

    # Newest first: the retraction, then the rumour, then the thesis.
    assert view |> document() |> Floki.find(".research-entry") |> Floki.attribute("data-entry-id") ==
             Enum.map([retraction, rumour, thesis], &to_string(&1.id))

    rumoured = entry(view, rumour)

    assert text(rumoured, ".research-entry__head") ==
             "Evidence Awareness ##{rumour.id} · 2026-07-10 · Agent"

    assert text(rumoured, ".research-entry__marker--superseded") ==
             "Superseded by ##{retraction.id}"

    assert "research-entry--superseded" in classes(view, "#research-entry-#{rumour.id}")

    retracting = entry(view, retraction)
    assert text(retracting, ".research-entry__head") =~ "Retraction"
    assert text(retracting, ".research-entry__marker") == "Retracts ##{rumour.id}"

    assert text(retracting, ".research-entry__body") ==
             "Checked the 10-Q: no dispute disclosed. Withdrawn."

    # Nothing edits or removes an entry.
    assert view |> document() |> Floki.find(".research-timeline [phx-click]") == []
  end

  # User story (ADR-0044 §6 — the operator can append from the pane):
  # As a local portfolio maintainer,
  # I want to append an entry from the Research tab as the operator,
  # so that my own decisions and checks land in the same log the agent reads.
  #
  # Acceptance criteria:
  # - The form appends an entry with author operator; the timeline shows it
  #   at once and the thesis state updates.
  # - A retraction without a target is refused, and the error says why.
  test "the operator appends a thesis from the pane", %{conn: conn} do
    security = security!()
    view = research(conn, security)
    assert thesis(view) =~ "No thesis recorded"

    # Choosing the thesis kind reveals the thesis-only fields.
    view |> form(@form, note: %{kind: "thesis"}) |> render_change()

    view
    |> form(@form,
      note: %{
        kind: "thesis",
        body: "Compounder; hold while ROIC > 15%.",
        source_quality: "primary",
        as_of: "2026-09-01",
        conviction: "medium",
        invalidation_condition: "ROIC below 15% for a year",
        time_stop: "2027-09-01"
      }
    )
    |> render_submit()

    [note] = Knowledge.list_notes(security.id)
    assert {note.author, note.kind, note.conviction} == {:operator, :thesis, :medium}
    assert note.invalidation_condition == "ROIC below 15% for a year"
    assert note.time_stop == ~D[2027-09-01]

    state = thesis(view)
    assert state =~ "Intact"
    assert state =~ "Compounder; hold while ROIC > 15%."
    assert state =~ "Conviction Medium"

    assert view |> entry(note) |> text(".research-entry__head") ==
             "Thesis Primary source ##{note.id} · 2026-09-01 · Operator"

    assert render(view) =~ "Entry appended."

    view
    |> form(@form,
      note: %{
        kind: "retraction",
        body: "withdrawn",
        source_quality: "primary",
        as_of: "2026-09-02"
      }
    )
    |> render_submit()

    assert texts(view, @errors) == ["Supersedes: a retraction must supersede an entry"]
    assert length(Knowledge.list_notes(security.id)) == 1
  end

  # User story (ADR-0044 §6):
  # As the operator reading a log of wrong findings and proposals,
  # I want a retracted thesis to name the retraction and its reason, an entry
  # that replaces another to say which, and a machine's proposal to be marked
  # as one,
  # so that nothing withdrawn or unconfirmed reads as a finding of mine.
  test "a retracted thesis, a replacement and a proposal each say what they are",
       %{conn: conn} do
    security = security!()

    thesis =
      append!(security, %{kind: "thesis", body: "turnaround by 2027", as_of: ~D[2026-05-01]})

    retraction =
      append!(security, %{
        kind: "retraction",
        body: "management guided down twice",
        supersedes_id: thesis.id,
        as_of: ~D[2026-08-20]
      })

    old_risk = append!(security, %{kind: "risk", body: "FX exposure", as_of: ~D[2026-06-01]})

    new_risk =
      append!(security, %{
        kind: "risk",
        body: "FX exposure now hedged",
        supersedes_id: old_risk.id,
        as_of: ~D[2026-07-01]
      })

    proposal =
      append!(security, %{
        author: "local_model",
        machine_generated: true,
        source_url: "https://example.invalid/filing",
        source_quality: "unverified",
        body: "extracted: dividend raised",
        valid_until: ~D[2026-12-31],
        as_of: ~D[2026-08-25]
      })

    view = research(conn, security)

    # The stored reason stands isolated, so it cannot reorder the sentence
    # (E25 S7, G20). A thesis without a conviction shows the dash.
    state = view |> element(~s([data-role="thesis-state"])) |> render()
    assert state =~ "Retracted by ##{retraction.id}: <bdi>management guided down twice</bdi>"
    assert thesis(view) =~ "Conviction —"

    assert view |> entry(new_risk) |> text(".research-entry__marker") ==
             "Replaces ##{old_risk.id}"

    proposed = entry(view, proposal)
    assert text(proposed, ".research-entry__head") =~ "Local model · machine-generated proposal"
    assert attribute(proposed, "a", "href") == "https://example.invalid/filing"
    assert text(proposed, ".research-entry__facts") =~ "Valid until 2026-12-31"
  end

  # The log of one security: an entry with all four fields and a long link,
  # one with a headline only, an older one without them, a superseded one
  # with a headline and the entry that supersedes it, a superseded one
  # without a headline, and a local model's proposal. Seven days, so that
  # each entry has a pin of its own or none.
  defp log! do
    security = security!()
    day = &Date.add(Clock.today(), &1)
    put_quotes!(security, for(n <- 60..1//-1, do: {day.(-n), "#{100 + rem(n, 5)}"}))

    full =
      append!(
        security,
        %{
          as_of: day.(-50),
          headline: "Quarterly report: revenue above its own outlook",
          event_type: "earnings",
          tone: 1,
          source_url: @long_link
        },
        news_label_id: 7
      )

    headline_only = append!(security, %{as_of: day.(-40), headline: "Board meets on the outlook"})

    older =
      append!(security, %{
        as_of: day.(-30),
        author: "operator",
        body: "AGM approved the dividend as proposed.",
        source_url: "https://ir.example/agm-2026"
      })

    superseded =
      append!(
        security,
        %{
          as_of: day.(-20),
          headline: "Report expects a profit warning",
          event_type: "guidance",
          tone: -1,
          source_quality: "unverified"
        },
        news_label_id: 8
      )

    superseding =
      append!(security, %{
        as_of: day.(-10),
        headline: "Board confirms the outlook",
        event_type: "guidance",
        tone: 0,
        source_url: "https://IR.Example/Report",
        supersedes_id: superseded.id
      })

    unheaded = append!(security, %{as_of: day.(-8)})
    append!(security, %{as_of: day.(-7), supersedes_id: unheaded.id})

    proposal =
      append!(security, %{
        as_of: day.(-5),
        author: "local_model",
        machine_generated: true,
        source_quality: "unverified",
        source_url: "https:///filing"
      })

    %{
      security: security,
      day: day,
      full: full,
      headline_only: headline_only,
      older: older,
      superseded: superseded,
      superseding: superseding,
      unheaded: unheaded,
      proposal: proposal
    }
  end

  # The entry's second line, its no-break spaces read as spaces.
  defp label(entry),
    do: for(line <- texts(entry, ".research-entry__label"), do: squish(plain(line)))

  defp plain(text), do: String.replace(text, "\u00A0", " ")

  # User story (ADR-0056 D8 and E2; Sprint 29 N3, board 03 A):
  # As the operator reading a security's research log,
  # I want an entry's headline first, behind the chart pin's glyph, with its
  # event type and tone in words under it, „machine-made“ where they came
  # from a news label, a superseded entry saying it is not on the chart, and
  # its link shown as the link's domain,
  # so that I read on the log what the agent reads and the chart draws.
  #
  # Acceptance criteria:
  # - An entry reads its headline behind the glyph of its tone (a plus, a
  #   minus, none inside for a neutral one or none stated) and the words of
  #   its event type and tone, which are the API's for the same entry.
  # - „machine-made“ stands only beside a label's words, its title saying
  #   where they came from; a proposal keeps „machine-generated proposal“.
  # - An entry without a headline has neither line, a superseded one too.
  # - The chart draws a pin for each headline that stands, its tooltip the
  #   same two lines with the date, and none for the superseded one.
  # - A link's text is its host, „link“ where it has none; its href is the
  #   stored link, which is printed nowhere in the entry.
  test "an entry's lines read as the API answers them and the chart draws them", %{conn: conn} do
    log = log!()
    view = research(conn, log.security)
    api = Map.new(api_notes(log.security), &{&1["id"], &1})

    for {name, headline, glyph, label, link} <- [
          {:full, "Quarterly report: revenue above its own outlook", {"note-glyph--pos", 1},
           "Earnings · positive machine-made", "news.aggregator.example"},
          {:headline_only, "Board meets on the outlook", {"note-glyph--neu", 0}, nil, nil},
          {:older, nil, nil, nil, "ir.example"},
          {:superseded, "Report expects a profit warning", {"note-glyph--neg", 1},
           "Guidance · negative machine-made · not on the chart, as it is superseded", nil},
          {:superseding, "Board confirms the outlook", {"note-glyph--neu", 0},
           "Guidance · neutral", "ir.example"},
          {:unheaded, nil, nil, nil, nil},
          {:proposal, nil, nil, nil, "link"}
        ] do
      note = Map.fetch!(log, name)
      row = "#{name}"
      entry = entry(view, note)
      answered = api[note.id]

      assert texts(entry, ".research-entry__headline") == List.wrap(headline), row
      assert answered["headline"] == headline, row
      assert label(entry) == List.wrap(label), row

      glyphs =
        for drawn <- Floki.find(entry, ".research-entry__headline .note-glyph"),
            do:
              {drawn |> classes(".note-glyph") |> List.last(), length(Floki.find(drawn, "path"))}

      assert glyphs == List.wrap(glyph), row

      links = Floki.find(entry, ".research-entry__facts a")
      assert Enum.map(links, &text/1) == List.wrap(link), row
      assert Floki.attribute(links, "href") == List.wrap(answered["source_url"]), row
      refute text(entry) =~ "redirect?", row

      assert text(entry) =~ "machine-made" == (answered["news_label_id"] != nil), row
      assert text(entry) =~ "machine-generated proposal" == (name == :proposal), row
    end

    assert Map.take(api[log.full.id], ~w(event_type tone news_label_id source_url)) ==
             %{
               "event_type" => "earnings",
               "tone" => 1,
               "news_label_id" => 7,
               "source_url" => @long_link
             }

    assert api[log.superseded.id]["superseded"] == true

    assert view |> entry(log.full) |> attribute(".research-entry__label .badge", "title") ==
             "Event type and tone taken from a model's labelling of the story; confirmed by the write"

    chart = open(conn, "/securities/#{log.security.id}?tab=chart")

    pins =
      for pin <- chart |> document() |> Floki.find("g.note-pin") do
        {pin |> Floki.attribute("data-date") |> hd(), pin |> Floki.find("title") |> Floki.text()}
      end

    drawn =
      for {days, headline, words} <- [
            {-50, "Quarterly report: revenue above its own outlook", "Earnings · positive · "},
            {-40, "Board meets on the outlook", ""},
            {-10, "Board confirms the outlook", "Guidance · neutral · "}
          ] do
        day = log.day.(days)
        {Date.to_iso8601(day), headline <> "\n" <> words <> Format.date(day)}
      end

    assert pins == drawn
  end

  # User story (ADR-0056 D8: the privacy mode keeps the pins):
  # As the operator showing the screen to someone with the privacy mode on,
  # I want the entry's lines kept, in my language,
  # so that the log reads the same: they name no amount.
  test "the privacy mode keeps the entry's lines, in the page's language", %{conn: conn} do
    log = log!()

    view =
      conn
      |> german()
      |> put_preference_cookie("portfolixir_privacy", "on")
      |> research(log.security)

    full = entry(view, log.full)

    assert text(full, ".research-entry__headline") ==
             "Quarterly report: revenue above its own outlook"

    assert label(full) == ["Zahlen · positiv maschinell"]

    assert label(entry(view, log.superseded)) ==
             ["Ausblick · negativ maschinell · nicht im Diagramm, weil ersetzt"]
  end

  # User story (Sprint 29 N4; board 03 ⑧ A):
  # As the operator appending a finding to a security's research log,
  # I want to give it a headline, an event type and a tone in the form,
  # as the agent can over notes.append,
  # so that my own entry is drawn on the chart and reads as the agent's.
  #
  # Acceptance criteria:
  # - With the kind Evidence the form offers „Headline“ with its hint,
  #   „Event type“ and „Tone“ (each first „— not stated —“) after
  #   „Supersedes“ and before „Entry“. The headline has no maxlength: a
  #   paste cut in silence would be worse than the refusal.
  # - Submitting them appends an entry by the operator that reads them; the
  #   API answers what was typed, with no news label.
  # - The form is empty again after the save, the kind back to Evidence.
  test "the operator writes a headline, an event type and a tone on an evidence entry",
       %{conn: conn} do
    security = security!()
    view = research(conn, security)
    untouched = controls(view)
    assert untouched["kind"] == "evidence"

    names = view |> node!(@form) |> Floki.find("[name]") |> Floki.attribute("name")

    assert names |> Enum.drop_while(&(&1 != "note[supersedes_id]")) |> Enum.take(5) ==
             ~w(note[supersedes_id] note[headline] note[event_type] note[tone] note[body])

    assert attribute(view, "#{@form} input[name='note[headline]']", "aria-describedby") ==
             "research-headline-hint"

    assert attribute(view, "#{@form} input[name='note[headline]']", "maxlength") == nil

    assert text(view, "#{@form} #research-headline-hint") ==
             "At most 80 characters, one line. Only an entry with a headline is drawn as a pin on the chart."

    options = fn field ->
      view |> node!("#{@form} select[name='note[#{field}]']") |> Floki.find("option")
    end

    assert Enum.flat_map(options.("event_type"), &Floki.attribute(&1, "value")) ==
             ["" | SecurityNote.event_types()]

    words = Enum.map(options.("event_type"), &text/1)
    assert hd(words) == "— not stated —"
    assert "M&A" in words

    assert Enum.map(options.("tone"), &{&1 |> Floki.attribute("value") |> hd(), text(&1)}) ==
             [{"", "— not stated —"}, {"1", "positive"}, {"0", "neutral"}, {"-1", "negative"}]

    typed = %{
      "kind" => "evidence",
      "headline" => "Quarterly report: revenue above its own outlook",
      "event_type" => "earnings",
      "tone" => "1",
      "body" => "Revenue came in above the July outlook.",
      "source_quality" => "primary",
      "as_of" => "2026-10-30",
      "source_url" => "https://ir.example/reports/q3-2026"
    }

    view |> form(@form, note: typed) |> render_submit()
    assert render(view) =~ "Entry appended."

    [api] = api_notes(security)
    assert Map.take(api, Map.keys(typed)) == %{typed | "tone" => 1}
    assert {api["author"], api["news_label_id"]} == {"operator", nil}

    entry = node!(view, "#research-entry-#{api["id"]}")
    assert text(entry, ".research-entry__headline") == typed["headline"]
    assert [_plus] = Floki.find(entry, ".research-entry__headline .note-glyph--pos")
    assert label(entry) == ["Earnings · positive"]

    assert controls(view) == untouched
  end

  # User story (Sprint 29 N4; board 03 ⑧ A, the thesis frame):
  # As the operator choosing the kind of an entry,
  # I want the three fields only on the kinds that carry them,
  # so that a thesis, a risk or a decision is never offered a pin.
  #
  # Acceptance criteria:
  # - Evidence and event result offer them, every other kind none, nor their
  #   hint; a thesis saved then carries none of the three.
  # - An event result with a headline and a negative tone is saved and
  #   reads them.
  test "the headline, event type and tone show on evidence and event result only",
       %{conn: conn} do
    security = security!()
    view = research(conn, security)

    for kind <- SecurityNote.kinds() do
      view |> form(@form, note: %{kind: kind}) |> render_change()
      offered = view |> controls() |> Map.take(@marker_fields) |> Map.keys() |> Enum.sort()
      carries? = kind in ~w(evidence event_result)

      assert offered == if(carries?, do: Enum.sort(@marker_fields), else: []), kind
      assert has_element?(view, "#research-headline-hint") == carries?, kind
    end

    for {kind, fields} <- [
          {"thesis", %{}},
          {"event_result",
           %{headline: "Guidance cut after the strike", event_type: "guidance", tone: "-1"}}
        ] do
      view |> form(@form, note: %{kind: kind}) |> render_change()

      entry = %{kind: kind, body: "Synthetic.", source_quality: "primary", as_of: "2026-10-01"}
      view |> form(@form, note: Map.merge(entry, fields)) |> render_submit()
    end

    saved = Map.new(api_notes(security), &{&1["kind"], Map.take(&1, ["id" | @marker_fields])})

    assert Map.delete(saved["thesis"], "id") == Map.new(@marker_fields, &{&1, nil})

    assert %{
             "id" => id,
             "headline" => "Guidance cut after the strike",
             "event_type" => "guidance",
             "tone" => -1
           } = saved["event_result"]

    assert view |> node!("#research-entry-#{id}") |> label() == ["Guidance · negative"]
  end

  # User story (E25 S6, F44 and G01; Sprint 29 N4, board 03 ⑨ A):
  # As the operator appending to a log that is never edited,
  # I want an entry the log cannot take refused in the form's error list, in
  # my language, the field named and what I typed still there,
  # so that I correct one field instead of writing the entry again.
  #
  # Acceptance criteria:
  # - Each refused value is named as "Field: message", in English and in
  #   German; nothing is appended and the thesis state stays.
  # - Every control keeps what was typed, the source quality too, which an
  #   entry never edited would else state better than it is.
  # - A refused headline is marked invalid, and no other field is.
  # - Corrected, the same entry is saved, the list and the mark gone.
  test "a refused entry names the field, appends nothing and keeps what was typed",
       %{conn: conn} do
    max = Text.entry_body_max()
    tomorrow = Clock.today() |> Date.add(1) |> Date.to_iso8601()

    rows = [
      {"headline", String.duplicate("ä", 81), "Headline: should be at most 80 character(s)",
       "Überschrift: darf höchstens 80 Zeichen lang sein"},
      {"body", String.duplicate("a", max + 1), "Entry: should be at most #{max} character(s)",
       "Eintrag: darf höchstens #{max} Zeichen lang sein"},
      {"as_of", tomorrow, "As of: must not be in the future",
       "Stichtag: darf nicht in der Zukunft liegen"},
      {"as_of", "not-a-date", "As of: is invalid", "Stichtag: ist ungültig"}
    ]

    for {locale, conn, could_not} <- [
          {"en", conn, "Could not append the entry."},
          {"de", german(conn), "Eintrag konnte nicht angehängt werden."}
        ] do
      security = create_security!(name: "Refused Entries #{locale}", ticker: nil)
      kept = append!(security, %{})
      typed = typed(kept)
      view = research(conn, security)
      view |> form(@form, note: %{kind: typed["kind"]}) |> render_change()
      state = thesis(view)

      for {field, value, en, de} <- rows do
        row = "#{locale}, #{field} #{String.slice(value, 0, 12)}"
        refused = Map.put(typed, field, value)
        view |> form(@form, note: refused) |> render_submit()

        assert texts(view, @errors) == [if(locale == "de", do: de, else: en)], row
        assert render(view) =~ could_not, row
        assert controls(view) == refused, row
        assert marked(view) == if(field == "headline", do: ["note[headline]"], else: []), row
        assert Enum.map(Knowledge.list_notes(security.id), & &1.id) == [kept.id], row
        assert thesis(view) == state, row
      end

      eighty = String.duplicate("ä", 80)
      view |> form(@form, note: Map.put(typed, "headline", eighty)) |> render_submit()

      assert [%{headline: ^eighty, source_quality: :unverified, tone: 0}, _kept] =
               Knowledge.list_notes(security.id)

      assert {texts(view, @errors), marked(view)} == {[], []}, locale
    end
  end

  # User story (Sprint 29 N4, closing act D1; board 03 ⑨ „Die Eingaben
  # bleiben stehen“):
  # As the operator who typed an entry and then picks another kind,
  # I want what I typed kept, the kind I picked among it,
  # so that changing the kind never costs me the entry.
  #
  # Acceptance criteria:
  # - Every control the new kind shows holds what was typed.
  # - A field the kind does not show is shown again as typed when a kind
  #   that has it comes back.
  test "a kind change keeps what was typed", %{conn: conn} do
    security = security!()
    typed = security |> append!(%{}) |> typed()
    view = research(conn, security)

    thesis = %{
      "conviction" => "low",
      "invalidation_condition" => "margin below 40%",
      "time_stop" => "2027-03-31"
    }

    change = fn note -> view |> form(@form, note: note) |> render_change() end
    shared = Map.drop(typed, @marker_fields)

    change.(typed)
    assert controls(view) == typed

    change.(%{"kind" => "thesis"})
    change.(thesis)
    assert controls(view) == shared |> Map.merge(thesis) |> Map.put("kind", "thesis")

    change.(%{"kind" => "decision"})
    assert controls(view) == Map.put(shared, "kind", "decision")

    change.(%{"kind" => "evidence"})
    assert controls(view) == Map.put(typed, "kind", "evidence")

    change.(%{"kind" => "thesis"})
    assert controls(view) == shared |> Map.merge(thesis) |> Map.put("kind", "thesis")
  end

  # User story (Sprint 29 N4, closing act D2; board 03 ⑨):
  # As the operator whose headline was refused and who then picks a kind
  # without a headline,
  # I want the refusal of a field no longer shown to go with it,
  # so that the form names no error I cannot see or fix.
  test "a kind change drops the refusal of a field it no longer renders", %{conn: conn} do
    view = research(conn, security!())

    typed = %{
      kind: "evidence",
      headline: String.duplicate("a", 81),
      body: "Synthetic finding.",
      source_quality: "primary",
      as_of: "2026-10-30"
    }

    view |> form(@form, note: typed) |> render_submit()
    assert [_headline] = texts(view, @errors)
    assert marked(view) == ["note[headline]"]

    # The mark shows only where the headline is drawn, so read it back there.
    for kind <- ["thesis", "evidence"] do
      view |> form(@form, note: %{kind: kind}) |> render_change()
      assert {kind, texts(view, @errors), marked(view)} == {kind, [], []}
      assert controls(view)["body"] == typed.body, kind
    end
  end

  # User story (E25 S6, F15, decision T-5):
  # As the operator reading the research log,
  # I want an entry I append from the page to carry only what the form asks
  # for, with its provenance stated by the system,
  # so that no crafted submit can mark my entry a machine-generated proposal
  # or file it under another security.
  #
  # Acceptance criteria:
  # - A submit carrying machine_generated, author, security_id or any other
  #   key the form does not render stores an operator entry, not
  #   machine-generated, on the security the page shows.
  test "the research form stores only the keys it renders", %{conn: conn} do
    security = security!()
    other = create_security!(name: "Elsewhere Co.", ticker: "ELSW")
    view = research(conn, security)

    view
    |> element(@form)
    |> render_submit(%{
      note: %{
        kind: "evidence",
        body: "Order book read from the half-year report.",
        source_quality: "primary",
        as_of: "2026-09-01",
        source_url: "https://example.invalid/report",
        machine_generated: "true",
        author: "local_model",
        security_id: other.id
      }
    })

    assert render(view) =~ "Entry appended."
    assert [note] = Knowledge.list_notes(security.id)
    assert {note.machine_generated, note.author} == {false, :operator}
    assert Knowledge.list_notes(other.id) == []
  end

  # User story (Sprint 29 N4; board 03 ⑨: the grid's border rule won over
  # the general one, in both forms):
  # As the operator whose field is refused,
  # I want its border red, in the research form and in „To the research
  # log“ alike,
  # so that the refused field is seen, not only read in the list.
  #
  # Acceptance criteria:
  # - app.css carries `.research-entry-form__grid [aria-invalid="true"]`
  #   with the danger colour's border, after the grid's own border rule
  #   (whose specificity it outranks).
  test "a refused field's border is red inside the form's grid" do
    css = File.read!("priv/static/app.css")

    assert [rule] =
             Regex.run(~r/\.research-entry-form__grid \[aria-invalid="true"\] \{[^}]*\}/s, css)

    assert rule =~ "border-color: var(--color-danger);"

    {grid_rule, _} = :binary.match(css, ".research-entry-form__grid textarea {\n  min-width: 0;")
    {invalid_rule, _} = :binary.match(css, rule)
    assert invalid_rule > grid_rule
  end
end
