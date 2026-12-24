defmodule PortfolixirWeb.SecurityStoriesTabTest do
  # ADR-0056 §8, §10 (Sprint 28, N8; board ux-design-2026-11-08-sprint28/01):
  # the security's tab „Nachrichten“ after Research. Its rows read through
  # the context function news.list answers from, and „Ins Research-Log“
  # opens a form pre-filled as notes.append with a cluster_id pre-fills it;
  # only its save writes, through the same write (NFR-10). What that write
  # stores of a label is promotion_test.exs. Synthetic names and hosts only.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Portfolixir.NewsFixtures, only: [label!: 2, security!: 1, story!: 2]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, node!: 2, open: 2, text: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.News.Item
  alias Portfolixir.News.Reads
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  @form "#story-promotion-form"

  defp news(conn, security), do: open(conn, "/securities/#{security.id}?tab=news")

  defp open_form(view, story) do
    view |> element("#open-promotion-#{story.id}") |> render_click()
    view
  end

  defp save(view, params \\ %{}) do
    view |> form(@form, %{"promotion" => params}) |> render_submit()
  end

  defp row(view, story), do: node!(view, "#security-stories-table tr[data-story='#{story.id}']")

  defp stories(security),
    do: api_data("/api/v1/news/stories", %{security_id: security.id, fields: "std"})["rows"]

  # A labelled story of a new security named `name`, and the security.
  defp labelled!(name, title) do
    security = security!(name)
    story = story!(security, title: title)
    label!(story.id, event_type: "product", tone: 1, materiality: 2)
    {security, story}
  end

  # User story (ADR-0056 §10; plan D-5, board 01):
  # As the operator reading a security's page,
  # I want a tab „Nachrichten“ after Research listing the security's
  # stories as the agent reads them — source, tier, time and the outside
  # model's label marked „maschinell“, its event type in words,
  # so that I see on the security what the agent sees, and which stories
  # are already in the research log.
  #
  # Acceptance criteria:
  # - The tab sits after Research and before Predictions; a click on it
  #   patches the address.
  # - Each row is a story news.list (fields=std) answers for the security,
  #   in its order: the title, the source's domain and tier, the time in
  #   UTC and the label (event type translated, never its code; the
  #   materiality; „machine-made“), or „no label“.
  # - A security without stories states it in the house's empty state.
  test "the tab lists the security's stories as news.list answers them", %{conn: conn} do
    security = security!("Northwind Harbour Logistics AG")
    capital = story!(security, title: "Northwind Harbour announces a synthetic capital increase")
    label!(capital.id, event_type: "capital_measure", tone: 1, materiality: 2)
    earnings = story!(security, title: "Northwind Harbour reports synthetic results")
    label!(earnings.id, event_type: "earnings", tone: 0, materiality: 1)
    bare = story!(security, title: "Northwind Harbour named in a market wrap")

    path = "/securities/#{security.id}"
    view = open(conn, path)

    tabs =
      view
      |> document()
      |> Floki.find("[data-tab-level='2'] [role='tab']")
      |> Floki.attribute("phx-value-tab")

    assert tabs |> Enum.drop_while(&(&1 != "research")) |> Enum.take(3) ==
             ["research", "news", "predictions"]

    view |> element("[role='tab'][phx-value-tab='news']") |> render_click()
    assert_patch(view, path <> "?tab=news")

    rows = stories(security)
    assert length(rows) == 3

    shown = view |> document() |> Floki.find("#security-stories-table tr[data-story]")
    assert Floki.attribute(shown, "data-story") == Enum.map(rows, &to_string(&1["id"]))

    for {row, listed} <- Enum.zip(shown, rows) do
      {:ok, at, 0} = DateTime.from_iso8601(listed["at"])
      # The API cuts a list's title at 80, the tab at 160.
      assert text(row, "[data-role='story-title']") =~ String.trim_trailing(listed["title"], "…")
      assert text(row, "[data-role='story-source']") =~ listed["domain"]
      assert text(row, "[data-role='story-source']") =~ listed["tier"]

      assert text(row, "[data-role='story-time']") =~
               Format.date(DateTime.to_date(at)) <> " " <> Calendar.strftime(at, "%H:%M")

      assert text(row, "button[phx-click='open_promotion']") == "To the research log"
    end

    label = fn story -> view |> row(story) |> text("[data-role='story-label']") end
    assert label.(capital) =~ "Capital measure"
    assert label.(capital) =~ "materiality 2"
    assert label.(capital) =~ "machine-made"
    assert label.(earnings) =~ "Earnings"
    assert label.(bare) == "no label"

    quiet = conn |> german() |> news(security!("Quiet Harbour AG"))
    assert text(quiet, "[data-role='stories-basis']") =~ "Zeiten in UTC"
    assert "empty-state" in classes(quiet, "#security-stories-empty")
    refute has_element?(quiet, "#security-stories-table")
  end

  # User story (ADR-0056 §8, A2; ADR-0044's amendment of 2026-11-06;
  # NFR-10; plan D-1, criterion 5):
  # As the operator who judged a story worth keeping,
  # I want „Ins Research-Log“ to open the note form pre-filled from the
  # story exactly as the agent's notes.append with cluster_id fills it,
  # and only my save to write,
  # so that nothing a machine proposed lands until I confirm it, and what I
  # confirm carries the story's provenance.
  #
  # Acceptance criteria:
  # - Opening the form writes nothing: no entry, no journal entry, the
  #   story not promoted.
  # - The form proposes kind evidence, the headline cut at 80 on a word
  #   boundary as the write cuts it, the label's event type (in words) and
  #   tone, and states the story's as-of date and source quality, which the
  #   write takes from the story.
  # - Cancel closes it and writes nothing; its save is the primary action.
  # - Saving with a body writes exactly one entry, through the write
  #   notes.append with cluster_id uses: the proposal as stored, the
  #   label's id kept as provenance, the author the operator, journaled
  #   under the UI actor; the story's members read promoted and name the
  #   note, and the row reads „kept“ instead of offering the write.
  test "the form is pre-filled as notes.append pre-fills it, and only its save writes",
       %{conn: conn} do
    security = security!("Northwind Harbour Logistics AG")

    title =
      "Northwind Harbour Logistics announces a synthetic capital increase " <>
        "to fund the new terminal and its rail link"

    story = story!(security, title: title)
    label = label!(story.id, event_type: "capital_measure", tone: 1, materiality: 2)
    representative = Repo.get!(Item, story.representative_item_id)

    view = conn |> news(security) |> open_form(story)

    assert Knowledge.list_notes(security.id) == []
    assert Journal.list_entries(resource_type: "security_note") == []
    assert representative.status != :promoted

    headline = Reads.clip_spelled_words(title, SecurityNote.headline_max())
    assert String.ends_with?(headline, "…")
    as_of = Clock.local_date(representative.published_at)

    assert attribute(view, "#{@form} input[name='promotion[headline]']", "value") == headline

    for {field, words} <- [
          {"kind", "Evidence"},
          {"event_type", "Capital measure"},
          {"tone", "positive"}
        ] do
      assert text(view, "#{@form} select[name='promotion[#{field}]'] option[selected]") == words
    end

    assert text(view, "[data-role='promotion-as-of']") == Format.date(as_of)
    assert text(view, "[data-role='promotion-quality']") == "Primary source"

    assert text(view, "#{@form} button[type='submit'].button-primary") ==
             "Save to the research log"

    view |> element("#story-promotion-cancel") |> render_click()
    refute has_element?(view, @form)
    assert Knowledge.list_notes(security.id) == []

    view |> open_form(story) |> save(%{"body" => "Kept: the raise funds the terminal."})

    assert [note] = Knowledge.list_notes(security.id)

    assert %{
             kind: :evidence,
             author: :operator,
             body: "Kept: the raise funds the terminal.",
             headline: ^headline,
             event_type: :capital_measure,
             tone: 1,
             as_of: ^as_of,
             source_quality: :primary
           } = note

    assert note.source_url == representative.canonical_url
    assert note.news_label_id == label.id

    assert [%{actor_type: :owner_ui}] = Journal.list_entries(resource_type: "security_note")

    members = Repo.all(from(i in Item, where: i.cluster_id == ^story.id))
    assert Enum.map(members, &{&1.status, &1.note_ids}) == [{:promoted, [note.id]}]

    refute has_element?(view, @form)
    assert view |> row(story) |> text("[data-role='story-kept']") =~ "kept"
    refute has_element?(view, "#open-promotion-#{story.id}")
    assert [%{"note_ids" => note_ids}] = stories(security)
    assert note_ids == [note.id]
  end

  # User story (ADR-0056 E2; Sprint 29 N4):
  # As the operator keeping a story in the research log,
  # I want the form's source named by the domain its link opens, as an
  # entry's is,
  # so that a 2,048-character link does not fill the form, and the domain I
  # read there is the one I get to.
  #
  # Acceptance criteria:
  # - The source reads the link's host, or „link“ for a link two readers
  #   take for different hosts; its href is the stored link, which is
  #   printed nowhere in the form.
  test "the form names its source by the domain the link opens", %{conn: conn} do
    security = security!("Linkfact Shipping AG")

    aggregated =
      "https://news.aggregator.example/articles/" <>
        String.duplicate("segment-abcdef0123456789/", 60) <> "end"

    rows =
      for {name, link, shown} <- [
            {"an aggregator's long link", aggregated, "news.aggregator.example"},
            {"a link with two readings", "https://attacker.example\\@ir.example/report", "link"}
          ] do
        story = story!(security, title: "Linkfact Shipping AG: #{name}")
        Item |> Repo.get_by!(cluster_id: story.id) |> overwrite!(canonical_url: link)
        {name, story, link, shown}
      end

    view = news(conn, security)

    for {name, story, link, shown} <- rows do
      open_form(view, story)
      assert text(view, "[data-role='promotion-source'] a") == shown, name
      assert attribute(view, "[data-role='promotion-source'] a", "href") == link, name
      refute text(view, @form) =~ "segment-", name
    end
  end

  # User story (ADR-0056 §8; ADR-0054 §4: an invisible character is spelled
  # where the operator sees it; N5's finding: such a title makes the
  # pre-filled headline invalid):
  # As the operator promoting a story whose title carries a character I
  # cannot see,
  # I want the headline to show it spelled, the refusal to name it in my
  # language, and to write my own,
  # so that the story still reaches the research log, without the hidden
  # character.
  #
  # Acceptance criteria:
  # - The headline is pre-filled with the character spelled, never raw, and
  #   a note says it must be written anew.
  # - Saving the proposal writes nothing and names the error at the
  #   headline; the form stays open with what was typed.
  # - The headline, the event type and the tone the operator then changes
  #   are the ones stored.
  test "a headline with an invisible character is spelled, refused and can be rewritten",
       %{conn: conn} do
    for {locale, conn, character, spelled, refusal} <- [
          {"en", conn, <<0x202E::utf8>>, "[U+202E]",
           "must not contain invisible characters (U+202E); retype the text without them"},
          {"de", german(conn), <<0x200B::utf8>>, "[U+200B]",
           "darf keine unsichtbaren Zeichen enthalten (U+200B)"}
        ] do
      title = &("Mirrored" <> &1 <> "Title Synthetic AG wins a contract")
      {security, story} = labelled!("Mirrored Title Synthetic AG #{locale}", title.(character))
      view = conn |> news(security) |> open_form(story)

      headline = "#{@form} input[name='promotion[headline]']"
      assert attribute(view, headline, "value") == title.(spelled), locale
      assert has_element?(view, "#{@form} [data-role='invisible-text-note']"), locale

      save(view, %{"body" => "Worth keeping."})
      assert Knowledge.list_notes(security.id) == [], locale
      assert text(view, "#{@form} [data-role='promotion-error-headline']") =~ refusal
      assert text(view, "#{@form} textarea[name='promotion[body]']") == "Worth keeping.", locale

      save(view, %{"headline" => "My own words", "tone" => "0", "event_type" => "legal"})
      assert [note] = Knowledge.list_notes(security.id)

      assert {note.headline, note.tone, note.event_type, note.body} ==
               {"My own words", 0, :legal, "Worth keeping."},
             locale
    end
  end

  # User story (ADR-0044's amendment: the writer may change any of the
  # pre-filled fields; the form offers „— not stated —“ for the event type
  # and the tone, and an empty headline):
  # As the operator keeping a story without the outside model's reading,
  # I want the event type, the tone and the headline I cleared to stay
  # cleared,
  # so that the entry states only what I confirmed, and no pin is drawn
  # for an entry I gave no headline.
  #
  # Acceptance criteria:
  # - The entry has no headline, event type or tone, and no label's id as
  #   provenance.
  test "a field the operator cleared is stored cleared, not re-filled from the story",
       %{conn: conn} do
    {security, story} = labelled!("Cleared Fields AG", "Cleared Fields AG wins a contract")
    view = conn |> news(security) |> open_form(story)

    save(view, %{"headline" => "", "event_type" => "", "tone" => "", "body" => "My reading."})

    assert [note] = Knowledge.list_notes(security.id)
    assert note.body == "My reading."

    assert {note.headline, note.event_type, note.tone, note.news_label_id} ==
             {nil, nil, nil, nil}
  end

  # User story (NFR-10: the save is the confirmation):
  # As the operator whose first save was refused,
  # I want what I changed before it to be what the second save stores,
  # so that a refusal never turns my change back into the proposal.
  #
  # Acceptance criteria:
  # - Every proposed field changed and saved with an empty text is refused
  #   naming the text; saved again with a text alone, the changes are
  #   stored.
  test "what the operator changed survives a refused save", %{conn: conn} do
    {security, story} = labelled!("Refused Save AG", "Refused Save AG wins a contract")
    view = conn |> news(security) |> open_form(story)

    save(view, %{
      "kind" => "event_result",
      "headline" => "My own words",
      "event_type" => "legal",
      "tone" => "0",
      "body" => ""
    })

    assert Knowledge.list_notes(security.id) == []
    assert has_element?(view, "#{@form} [data-role='promotion-error-body']")

    save(view, %{"body" => "Kept, read as neutral."})

    assert [note] = Knowledge.list_notes(security.id)

    assert {note.kind, note.headline, note.event_type, note.tone} ==
             {:event_result, "My own words", :legal, 0}
  end

  # User story (NFR-10; ADR-0056 §8: the date, the source link and the
  # source quality are the story's, shown, not offered):
  # As the operator saving an entry whose story changed after I opened
  # the form,
  # I want nothing written and the form to show the story as it is now,
  # so that I never confirm a date or a source I did not see.
  #
  # Acceptance criteria:
  # - The story's date moved after the form opened: the save writes
  #   nothing, the form shows the new date and a line saying the story
  #   changed, and keeps what was typed; saving again writes the entry.
  test "a story that changed after the form opened is shown anew, nothing written",
       %{conn: conn} do
    {security, story} = labelled!("Changed Story AG", "Changed Story AG wins a contract")
    view = conn |> news(security) |> open_form(story)
    moved = ~U[2026-10-01 09:00:00.000000Z]

    Repo.update_all(from(i in Item, where: i.cluster_id == ^story.id),
      set: [published_at: moved, published_at_claimed: moved]
    )

    save(view, %{"body" => "Typed before the change."})

    assert Knowledge.list_notes(security.id) == []
    assert has_element?(view, "[data-role='promotion-story-changed']")
    assert text(view, "[data-role='promotion-as-of']") == "2026-10-01"

    save(view)
    assert [note] = Knowledge.list_notes(security.id)
    assert {note.as_of, note.body} == {~D[2026-10-01], "Typed before the change."}
  end
end
