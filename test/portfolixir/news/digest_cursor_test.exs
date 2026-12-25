defmodule Portfolixir.News.DigestCursorTest do
  # ADR-0056 §9: the digest's consumer, its confirmed position, and what the
  # server signs for it, a cursor and a page token. A second confirmation runs
  # at the exact point of the first through `Portfolixir.Interleave`. Synthetic
  # names only.
  #
  # group: :digest_consumers -- a consumer's first read takes the one lock of
  # their count (`Portfolixir.News.DigestCursor`), which a sandboxed test holds
  # until it ends.
  use Portfolixir.DataCase, async: true, group: :digest_consumers

  alias Portfolixir.Interleave
  alias Portfolixir.News
  alias Portfolixir.News.DigestConsumer
  alias Portfolixir.News.DigestCursor
  alias Portfolixir.Repo

  @now ~U[2026-11-09 12:00:00.000000Z]
  @key :crypto.hash(:sha256, "synthetic cursor key")
  @other_key :crypto.hash(:sha256, "another synthetic key")

  defp at(hours), do: DateTime.add(@now, -hours, :hour)

  defp consumer!(name) do
    {:ok, consumer} = News.digest_consumer(name, nil, @now, @key)
    consumer
  end

  defp confirm(name, cursor), do: News.digest_consumer(name, cursor, @now, @key)

  defp cursor(consumer, hours, key \\ @key),
    do: News.issue_digest_cursor(consumer, at(hours), key)

  defp page(consumer, hours, key \\ @key),
    do: News.issue_digest_page(consumer, at(hours), ["rows.key", "categories.key"], key)

  defp position(name), do: Repo.get_by!(DigestConsumer, name: name).position

  # A tag of the right length that is not the server's.
  defp other_tag("A" <> rest), do: "B" <> rest
  defp other_tag(<<_first, rest::binary>>), do: "A" <> rest

  # User story (ADR-0056 §9; plan D-1 criterion 4):
  # As the operator whose agents read the digest under their own names,
  # I want the server to keep each one's confirmed position and to move it
  # only by that agent's confirmation, and only forward,
  # so that a run that breaks off reads again, and no agent moves another.
  #
  # Acceptance criteria:
  # - A new consumer starts 24 hours back; a later read without a confirmation
  #   leaves it there.
  # - A cursor confirmed moves its consumer to it; confirmed again, or an
  #   older one after it, it moves nothing.
  # - Another consumer's position stays.
  test "a consumer starts 24 hours back and is not moved by a read" do
    assert consumer!("reader").position == at(24)

    {:ok, later} = News.digest_consumer("reader", nil, DateTime.add(@now, 1, :hour), @key)
    assert later.position == at(24)
    assert position("reader") == at(24)
  end

  test "a confirmation moves its consumer alone, and never back" do
    morning = consumer!("morning-run")
    consumer!("evening-run")
    newer = cursor(morning, 5)

    for cursor <- [newer, newer, cursor(morning, 10)] do
      assert {:ok, confirmed} = confirm("morning-run", cursor)
      assert confirmed.position == at(5)
    end

    assert {position("morning-run"), position("evening-run")} == {at(5), at(24)}
  end

  # User story (ADR-0056 §9; plan D-1 criterion 4, D-8 carry-forward 5):
  # As the operator whose agent runs twice at once by mistake,
  # I want two confirmations of one consumer that race to end at the newer
  # position, never the older,
  # so that a slow run confirming late cannot make the next run skip back
  # and re-read, nor, worse, a fast run's newer cursor be undone.
  #
  # Acceptance criteria:
  # - Whichever of the two is committed while the other is between its read of
  #   the consumer and its write, the newer position stays.
  test "racing confirmations of one consumer end at the newer position" do
    for {name, first, second} <- [
          {"older-in-between", 5, 10},
          {"newer-in-between", 10, 5}
        ] do
      consumer = consumer!(name)

      {{:ok, _}, {:ok, _}} =
        Interleave.run(
          &(&1.query =~ "news_digest_consumers"),
          fn -> confirm(name, cursor(consumer, first)) end,
          fn -> confirm(name, cursor(consumer, second)) end
        )

      assert {name, position(name)} == {name, at(5)}
    end
  end

  # User story (ADR-0056 §9; plan D-8 carry-forward 1):
  # As the operator whose agents read the digest under their own names,
  # I want a cursor to confirm only the position the server signed for that
  # one consumer row,
  # so that no client skips stories by editing, forging or borrowing a
  # cursor, and a consumer removed and named again starts clean.
  #
  # Acceptance criteria:
  # - Every edit of the seconds (another hour, a leading zero or sign, a huge
  #   or no number, another base, a separator more) and of the tag (another of
  #   the same length, in another case, a letter of another script, white
  #   space, padding, an invisible character, a byte less, none) is refused and
  #   moves nothing.
  # - So is a cursor of another key, of another consumer, one whose name
  #   differs in case included, of the row a consumer of that name had before,
  #   of a name the server keeps no consumer for, and a page token.
  test "an edited cursor is refused and moves nothing" do
    cursor = "attacked-run" |> consumer!() |> cursor(1)
    [seconds, tag] = String.split(cursor, "~")
    unix = String.to_integer(seconds)

    # A letter of another script for the first of the tag, as long in
    # characters, then as long in bytes.
    [first_as_character, first_as_bytes] =
      for cut <- [1, 2], do: "\u0410" <> binary_part(tag, cut, byte_size(tag) - cut)

    seconds_edited =
      ["#{unix + 3600}", "#{unix - 3600}", "#{unix + 100 * 365 * 86_400}"] ++
        ["0#{seconds}", "+#{seconds}", "-#{seconds}", " #{seconds}", "#{seconds}.0"] ++
        ["0x#{Integer.to_string(unix, 16)}", String.duplicate("9", 40), "", "~#{seconds}"]

    tag_edited =
      [other_tag(tag), first_as_character, first_as_bytes, "~#{tag}", " #{tag}", "#{tag} "] ++
        [binary_part(tag, 0, byte_size(tag) - 1), "#{tag}==", "#{tag}\u200B", "", "#{tag}~#{tag}"] ++
        ([String.upcase(tag), String.downcase(tag)] -- [tag])

    for forged <-
          Enum.map(seconds_edited, &"#{&1}~#{tag}") ++
            Enum.map(tag_edited, &"#{seconds}~#{&1}") ++ ["~", "", "no-cursor"],
        do: assert({forged, confirm("attacked-run", forged)} == {forged, {:error, :not_issued}})

    assert position("attacked-run") == at(24)
    assert {:ok, %{position: confirmed}} = confirm("attacked-run", cursor)
    assert confirmed == at(1)
  end

  test "a cursor of another key, consumer or purpose is refused" do
    morning = consumer!("morning-run")
    removed = consumer!("recreated-run")
    Repo.delete!(removed)

    for name <- ["Morning-Run", "recreated-run"], do: consumer!(name)

    for {name, foreign, confirmed_by} <- [
          {"another key", cursor(morning, 1, @other_key), "morning-run"},
          {"the name in another case", cursor(morning, 1), "Morning-Run"},
          {"the row removed before", cursor(removed, 1), "recreated-run"},
          {"a consumer not kept", cursor(morning, 1), "night-run"},
          {"a page token", page(morning, 1), "morning-run"}
        ],
        do: assert({name, confirm(confirmed_by, foreign)} == {name, {:error, :not_issued}})

    refute Repo.get_by(DigestConsumer, name: "night-run")

    for name <- ["morning-run", "Morning-Run", "recreated-run"],
        do: assert(position(name) == at(24))
  end

  # User story (ADR-0056 §9, at least once):
  # As the operator whose agent pages a digest too long for one answer,
  # I want a page token to say where its consumer's read stands and nothing
  # else to pass for one,
  # so that no client skips rows by editing or borrowing a token.
  #
  # Acceptance criteria:
  # - A token reads back what it was issued with, the position the consumer
  #   had then, also after a confirmation moved it on.
  # - An edit of any of its parts, a separator more or another one, another
  #   key, another consumer and a cursor are refused.
  test "a page token is read back by its consumer alone, unedited" do
    reader = consumer!("reader")
    other = consumer!("other-reader")
    token = page(reader, 1)

    issued = %{position: at(24), until: at(1), keys: ["rows.key", "categories.key"]}
    assert News.verify_digest_page(reader, token, @key) == {:ok, issued}

    {:ok, moved} = confirm("reader", cursor(reader, 5))
    assert News.verify_digest_page(moved, token, @key) == {:ok, issued}

    parts = String.split(token, "~")
    assert length(parts) == 5

    edited =
      for index <- 0..4, do: parts |> List.update_at(index, &(&1 <> "0")) |> Enum.join("~")

    tag = List.last(parts)

    for refused <-
          edited ++
            [String.replace(token, tag, other_tag(tag)), token <> "~", "~" <> token] ++
            [String.replace(token, "~", "-"), cursor(reader, 1), "", "~"],
        do: assert({refused, News.verify_digest_page(reader, refused, @key)} == {refused, :error})

    assert News.verify_digest_page(reader, token, @other_key) == :error
    assert News.verify_digest_page(other, token, @key) == :error
  end

  # User story (ADR-0056 §9):
  # As the operator reading the consumers my agents created,
  # I want a name to be one plain identifier, with no lookalike or invisible
  # character making two consumers look like one,
  # so that a position is never confirmed under a name that reads like
  # another.
  #
  # Acceptance criteria:
  # - Letters, digits and . _ : / @ + -, starting with a letter or a digit, 64
  #   characters at most.
  # - A Cyrillic lookalike, a full-width letter, an invisible character, any
  #   white space and 65 characters are no consumer's name.
  # - Names that differ only in case are two consumers.
  test "a consumer's name is one plain identifier" do
    for name <- ["a", "7", "Morning.run_1:a/b@c+d-e", String.duplicate("a", 64)],
        do: assert({name, DigestCursor.name?(name)} == {name, true})

    for name <-
          ["", " run", "run run", "-run", "agent\n", "agent\u200B", "agent\u00A0"] ++
            ["\u0430gent", "\uFF41gent", String.duplicate("a", 65)],
        do: assert({name, DigestCursor.name?(name)} == {name, false})

    assert consumer!("Agent").id != consumer!("agent").id
  end
end
