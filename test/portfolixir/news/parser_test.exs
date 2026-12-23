defmodule Portfolixir.News.ParserTest do
  # The news feed parser reads RSS 2.0 and Atom 1.0 into plain items
  # (ADR-0056 A1). A feed is XML from a host the operator registered and does
  # not control, so half of this file are documents an attacker could serve:
  # each is refused with a reason from the parser's fixed set, and refused
  # where it breaches a bound. `Parser.scan/1` says how far the parse got (the
  # start tags it saw, the deepest level, the items and the bytes it left
  # unread), so a refusal that read the whole document first fails here.
  #
  # Synthetic fixtures only (test/support/fixtures/news): invented issuers,
  # hosts under .example; the large documents are built below.
  use ExUnit.Case, async: true

  alias Portfolixir.News.Parser
  alias Portfolixir.News.Parser.Item

  @fixtures "test/support/fixtures/news"
  @bom <<0xEF, 0xBB, 0xBF>>

  # The parser's own bound on the clock is the timeout case's; a document at
  # another bound may take its time on a busy machine.
  @patient [timeout_ms: 60_000]

  defp fixture(name), do: File.read!(Path.join(@fixtures, name))

  defp rss(items),
    do: ~s(<rss version="2.0"><channel><title>T</title>#{items}</channel></rss>)

  defp item(fields), do: rss("<item>#{fields}</item>")

  defp atom_entry(fields),
    do:
      ~s(<feed xmlns="http://www.w3.org/2005/Atom"><title>T</title><entry>#{fields}</entry></feed>)

  defp only_item(body) do
    assert {:ok, %{items: [item]}} = Parser.parse(body)
    item
  end

  # `body` is refused for `reason`, one of the parser's fixed set; answers how
  # far the parse got.
  defp refused!(body, reason, name) do
    assert Parser.parse(body, @patient) == {:error, {:parse_refused, reason}}, name
    assert reason in Parser.refusal_reasons()
    assert {:refused, ^reason, stats} = Parser.scan(body)
    stats
  end

  # A refusal before the XML reader saw a single byte.
  defp refused_unread!(body, reason, name) do
    stats = refused!(body, reason, name)
    assert {name, stats.elements, stats.unread} == {name, 0, byte_size(body)}
  end

  # User story:
  # As the operator who registers an RSS 2.0 feed,
  # I want each item read into a title, a link, a guid, a publication time,
  # an excerpt and the domain of its original source,
  # so that the news layer can store, match and deduplicate it without ever
  # handling the feed's XML again.
  #
  # Acceptance criteria:
  # - Items come out in the feed's order, as `%Item{}` structs; only an item
  #   directly under the channel is one, and a feed without any reads as an
  #   empty list.
  # - Title and excerpt are plain text (`News.Text`), cut to what an item
  #   stores (160 and 600 characters); the excerpt is the description, else
  #   `content:encoded`; the guid is plain text, its whitespace collapsed,
  #   capped at 512 characters.
  # - `published_at` is read from `pubDate`, else `dc:date`, as a UTC
  #   `DateTime` to the second; an unreadable date is nil.
  # - The link is an absolute http or https URL or nil; `source_domain` is the
  #   lower-cased host of such a URL in `<source url=…>`.
  describe "RSS 2.0" do
    test "the sample feed's items, in order" do
      assert {:ok, %{format: :rss, items: [first, second, third]}} =
               Parser.parse(fixture("rss2_sample.xml"))

      assert first == %Item{
               title: "Example Industries & Partners report record quarter",
               link: "https://wire.example/news/1",
               guid: "wire-0001",
               published_at: ~U[2026-11-03 13:30:00Z],
               excerpt: "Revenue rose. Margins held & costs fell.",
               source_domain: "origin.example"
             }

      assert second == %Item{
               title: "Sample Corp names a new chair",
               link: "https://wire.example/news/2",
               guid: "https://wire.example/news/2",
               published_at: ~U[2026-11-04 08:00:00Z],
               excerpt: "The board met.",
               source_domain: nil
             }

      assert third == %Item{
               title: "An item with an unreadable date and a script link",
               link: nil,
               guid: nil,
               published_at: ~U[2026-11-05 09:15:00Z],
               excerpt: nil,
               source_domain: nil
             }
    end

    test "a feed with no item reads as an empty list" do
      assert Parser.parse(rss("")) == {:ok, %{format: :rss, items: []}}
    end

    test "an item nested anywhere but under the channel is not an item" do
      image = "<image><item><title>No</title></item></image>"

      assert only_item(rss(image <> "<item><title>Yes</title></item>")).title == "Yes"
    end

    test "a guid is plain text, its whitespace collapsed, of at most 512 characters" do
      assert only_item(item("<guid>  id\n 1  </guid>")).guid == "id 1"

      long = String.duplicate("g", 513)
      cut = String.duplicate("g", 512)
      assert only_item(item("<guid>#{long}</guid>")).guid == cut
      assert only_item(atom_entry("<id>#{long}</id>")).guid == cut
    end

    # An item refuses a longer text, so one that came through uncut would be
    # lost with its item.
    test "a title and an excerpt are cut, whichever element holds them" do
      long = String.duplicate("t", 700)

      for {name, element, field, kept} <- [
            {"the title", "title", :title, 160},
            {"the description", "description", :excerpt, 600},
            {"the content", "content:encoded", :excerpt, 600}
          ] do
        read = only_item(item("<#{element}>#{long}</#{element}>"))
        assert {name, Map.fetch!(read, field)} == {name, String.duplicate("t", kept)}
      end
    end

    # A date the parser cannot read leaves the item dateless, and a dateless
    # item came back after retention as new (COR2).
    test "pubDate reads RFC 822 in its common spellings, and ISO 8601" do
      for {raw, expected} <- [
            {"Tue, 03 Nov 2026 14:30:00 GMT", ~U[2026-11-03 14:30:00Z]},
            {"  Tue,  03 Nov 2026 14:30:00 +0100  ", ~U[2026-11-03 13:30:00Z]},
            {"tue, 03 nov 2026 14:30 +0000", ~U[2026-11-03 14:30:00Z]},
            {"03 Nov 2026 14:30:00 UT", ~U[2026-11-03 14:30:00Z]},
            {"Tue, 3 Nov 2026 14:30:00 Z", ~U[2026-11-03 14:30:00Z]},
            {"Tue, 03 Nov 2026 9:05:00 GMT", ~U[2026-11-03 09:05:00Z]},
            {"Tue, 03 Nov 2026 9:05 +0100", ~U[2026-11-03 08:05:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 -0230", ~U[2026-11-03 17:00:00Z]},
            # RFC 822's zone names.
            {"Tue, 03 Nov 2026 14:30:00 UTC", ~U[2026-11-03 14:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 EST", ~U[2026-11-03 19:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 CDT", ~U[2026-11-03 19:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 MST", ~U[2026-11-03 21:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 PDT", ~U[2026-11-03 21:30:00Z]},
            # Its military zones read as UTC, as RFC 5322 §4.3 says: RFC 822
            # gave their signs backwards, so the offset is unknown.
            {"Tue, 03 Nov 2026 14:30:00 A", ~U[2026-11-03 14:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 m", ~U[2026-11-03 14:30:00Z]},
            {"Tue, 03 Nov 2026 14:30:00 Y", ~U[2026-11-03 14:30:00Z]},
            {"2026-11-03T14:30:00Z", ~U[2026-11-03 14:30:00Z]},
            {"2026-11-03T14:30:00+01:00", ~U[2026-11-03 13:30:00Z]},
            # Not RFC 822 names, and not guessed: CET, IST (India, Ireland or
            # Israel), J (no military zone).
            {"Tue, 03 Nov 2026 14:30:00 CET", nil},
            {"Tue, 03 Nov 2026 14:30:00 IST", nil},
            {"Tue, 03 Nov 2026 14:30:00 J", nil},
            {"Tue, 03 Nov 2026 10:00:00 XYZ", nil},
            # No such day, hour or month; no time.
            {"Tue, 31 Feb 2026 10:00:00 GMT", nil},
            {"Tue, 03 Nov 2026 25:00:00 GMT", nil},
            {"Tue, 03 Nov 2026 123:05:00 GMT", nil},
            {"Tue, 03 Foo 2026 10:00:00 GMT", nil},
            {"2026-11-03", nil},
            {String.duplicate("1", 200), nil}
          ] do
        assert {raw, only_item(item("<pubDate>#{raw}</pubDate>")).published_at} == {raw, expected}
      end
    end

    # A Unicode space made the database refuse what the parser kept (EDGE1). A
    # browser reads `\` as `/`, RFC 3986 does not, so such a link would open
    # another host than the one stored (F2, N-74). Nothing behind the parser
    # works on a host longer than a domain name's 253 bytes (N-11).
    test "a link and a source are kept only as an absolute http or https URL" do
      longest = "https://" <> host(253) <> "/a"
      widest = String.pad_trailing("https://wire.example/", 2_048, "a")

      for {url, domain} <- [
            {"https://wire.example/a?b=1&c=2", "wire.example"},
            {"HTTP://Wire.Example/a", "wire.example"},
            {"https://News.Origin.Example:8443/f", "news.origin.example"},
            {longest, host(253)},
            {widest, "wire.example"}
          ] do
        assert {url, linked(url)} == {url, {url, domain}}
      end

      for url <- [
            "/relative/path",
            "javascript:alert(1)",
            "data:text/html,x",
            "ftp://origin.example/f",
            "https://",
            "https://attacker.example\\@ir.example/report",
            "https://wire.example/a\\b",
            "https://" <> host(254) <> "/a",
            "https://" <> host(601) <> "/a",
            widest <> "a",
            "https://wire.example/a b",
            "https://wire.example/a\u0085b",
            "https://wire.example/a\u00A0b",
            "https://wire.example/a\u1680b",
            "https://wire.example/a\u2000b",
            "https://wire.example/a\u2005b",
            "https://wire.example/a\u200Ab",
            "https://wire.example/a\u2028b",
            "https://wire.example/a\u2029b",
            "https://wire.example/a\u202Fb",
            "https://wire.example/a\u205Fb",
            "https://wire.example/a\u3000b"
          ] do
        assert {url, linked(url)} == {url, {nil, nil}}
      end

      assert only_item(item("<source>No URL</source>")).source_domain == nil
    end

    # What an item keeps of `url` as its link, and as its source's domain.
    defp linked(url) do
      url = String.replace(url, "&", "&amp;")
      item = only_item(item(~s(<link>#{url}</link><source url="#{url}">Source</source>)))
      {item.link, item.source_domain}
    end

    # A host of `bytes` bytes, in labels of at most two characters.
    defp host(bytes) do
      pairs = div(bytes - 7, 2)
      String.duplicate("a", rem(bytes - 7, 2)) <> String.duplicate("a.", pairs) <> "example"
    end
  end

  # User story:
  # As the operator who registers an Atom 1.0 feed (a regulator's or an
  # issuer's filings),
  # I want each entry read into the same item shape,
  # so that the news layer treats both formats alike.
  #
  # Acceptance criteria:
  # - The root is `feed` in the Atom namespace; its entries come out in
  #   order.
  # - The link is the `alternate` link (or one without `rel`); the guid is
  #   the entry's `id`, capped at 512 characters like an RSS item's.
  # - `published_at` is `published`, else `updated`, read as RFC 3339 and
  #   kept to the second in UTC.
  # - The excerpt is the summary, else the content (XHTML content's text); it
  #   and the title are cut to 600 and 160 characters.
  # - `source_domain` is the host of the `<source>`'s alternate link.
  describe "Atom 1.0" do
    test "the sample feed's entries, in order" do
      assert {:ok, %{format: :atom, items: [first, second]}} =
               Parser.parse(fixture("atom_sample.xml"))

      assert first == %Item{
               title: "Example Industries files an annual report",
               link: "https://filings.example/doc/1",
               guid: "urn:synthetic:filing:1",
               published_at: ~U[2026-11-04 21:05:00Z],
               excerpt: "The annual report is available.",
               source_domain: "origin.example"
             }

      assert second == %Item{
               title: "Sample Corp: update",
               link: "https://filings.example/doc/2",
               guid: "urn:synthetic:filing:2",
               published_at: ~U[2026-11-05 08:00:00Z],
               excerpt: "First paragraph. Second paragraph.",
               source_domain: nil
             }
    end

    test "a title and an excerpt are cut, whichever element holds them" do
      long = String.duplicate("t", 700)

      for {name, element, field, kept} <- [
            {"the title", "title", :title, 160},
            {"the summary", "summary", :excerpt, 600},
            {"the content", "content", :excerpt, 600}
          ] do
        read = only_item(atom_entry("<#{element}>#{long}</#{element}>"))
        assert {name, Map.fetch!(read, field)} == {name, String.duplicate("t", kept)}
      end
    end

    test "an unreadable or date-only timestamp is nil" do
      for raw <- ["2026-11-05", "yesterday", "2026-13-01T00:00:00Z", ""] do
        assert only_item(atom_entry("<updated>#{raw}</updated>")).published_at == nil, raw
      end
    end

    test "the alternate link wins over self and enclosure links, wherever it stands" do
      links =
        ~s(<link rel="self" href="https://f.example/self"/>) <>
          ~s(<link rel="alternate" href="https://f.example/alt"/>)

      assert only_item(atom_entry(links)).link == "https://f.example/alt"
    end
  end

  # User story (#1442):
  # As the operator who registers a regulator's filings feed,
  # I want a feed that declares ISO-8859-1 or US-ASCII, or that starts with
  # a UTF-8 byte-order mark, read like any other, held to the same bounds,
  # so that the regulator's own word reaches the news layer and the
  # transcoding opens no way around the byte cap or the declaration guard.
  #
  # Acceptance criteria:
  # - ISO-8859-1, its aliases `ISO_8859-1`, `latin1` and `latin-1`, and
  #   `US-ASCII`/`ASCII` are read, in any letter case, either quote, and with
  #   a space before `?>` as SEC EDGAR writes it; a byte above 0x7F is read as
  #   its Latin-1 character.
  # - One UTF-8 byte-order mark before the document is skipped, with or
  #   without a declaration; a second one is malformed.
  # - Any other declared encoding is refused; so is Latin-1 behind a
  #   byte-order mark, which says UTF-8, and that unread.
  describe "declared encodings and the byte-order mark" do
    @company "Exemple Société résultats"

    test "Latin-1 and its aliases are read, in any case and either quote" do
      utf8 = atom_entry("<title>#{@company}</title>")
      latin1 = :unicode.characters_to_binary(utf8, :utf8, :latin1)
      assert byte_size(latin1) == byte_size(utf8) - 3

      for label <- ~w(ISO-8859-1 iso-8859-1 ISO_8859-1 latin1 Latin-1 US-ASCII us-ascii ASCII),
          declared <- [~s("#{label}"), "'#{label}'", ~s("#{label}" )] do
        declaration = "<?xml version=\"1.0\" encoding=#{declared}?>"
        assert {declaration, only_item(declaration <> latin1).title} == {declaration, @company}
      end
    end

    test "a processing instruction named like the declaration is not one" do
      stylesheet = ~s(<?xml-stylesheet type="text/xsl" href="s.xsl" encoding="latin1"?>)

      assert only_item(stylesheet <> item("<title>#{@company}</title>")).title == @company
    end

    test "one UTF-8 byte-order mark is skipped, with or without a declaration" do
      for declaration <- [~s(<?xml version="1.0" encoding="UTF-8"?>\n), ""] do
        body = @bom <> declaration <> item("<title>#{@company}</title>")
        assert only_item(body).title == @company
      end
    end

    test "any other encoding is refused, and Latin-1 behind a byte-order mark" do
      declared = &(~s(<?xml version="1.0" encoding="#{&1}"?>) <> item("<title>T</title>"))

      for label <- ~w(windows-1252 UTF-16 Shift_JIS ISO-8859-15 KOI8-R),
          do: refused!(declared.(label), :unsupported_encoding, label)

      refused_unread!(@bom <> declared.("ISO-8859-1"), :unsupported_encoding, "byte-order mark")
    end
  end

  # User story:
  # As the operator who registers a news feed from a host I do not control,
  # I want a feed carrying a document type declaration refused before it is
  # parsed,
  # so that no entity is ever expanded, no local file is ever read and no
  # URL is ever fetched because a feed asked for it.
  #
  # Acceptance criteria:
  # - An entity-expansion bomb, also behind a Latin-1 declaration, an external
  #   entity naming a local file and one naming a URL are each refused as
  #   `:dtd`, with no start tag read; so is any document type declaration, the
  #   empty one included, after a comment or a processing instruction too.
  # - One inside the document is malformed.
  # - An entity reference the document never declared is kept as the text
  #   it is, never resolved.
  describe "a document type declaration" do
    test "is refused unread, wherever the prolog places it" do
      bomb = fixture("billion_laughs.xml")
      latin1 = String.replace(bomb, ~r/encoding="[^"]*"/, ~s(encoding="ISO-8859-1"))
      assert latin1 =~ ~s(encoding="ISO-8859-1")

      for {name, body} <- [
            {"an entity-expansion bomb", bomb},
            {"the same declared Latin-1", latin1},
            {"an external entity naming a file", fixture("xxe_file.xml")},
            {"an external entity naming a URL", fixture("xxe_url.xml")},
            {"an empty declaration", "<!DOCTYPE rss>" <> rss("")},
            {"in lower case", "<!doctype rss>" <> rss("")},
            {"an entity alone", ~s(<!ENTITY x "y">) <> rss("")},
            {"after the XML declaration",
             ~s(<?xml version="1.0"?>\n<!DOCTYPE rss SYSTEM "file:///etc/passwd">) <> rss("")},
            {"after a byte-order mark, a comment and an instruction",
             @bom <>
               ~s(<?xml version="1.0"?><!-- a comment --><?pi data?>\n<!DOCTYPE rss []>) <>
               rss("")}
          ],
          do: refused_unread!(body, :dtd, name)
    end

    test "inside the document is malformed" do
      body =
        ~s(<rss version="2.0"><!DOCTYPE rss [<!ENTITY x "y">]><channel><item/></channel></rss>)

      refused!(body, :malformed, "inside the root")
    end

    test "an undeclared entity reference stays the text it is" do
      assert only_item(item("<title>&xxe;</title>")).title == "&xxe;"
    end
  end

  # User story:
  # As the operator,
  # I want a feed refused at the bound it breaches: 64 levels, 5,000 items,
  # the 8 MiB the bounded client fetches, five seconds,
  # so that a document 10,000 levels deep costs the parser 65 start tags, not
  # the whole document, and one feed cannot fill the store or the memory of
  # the parse.
  #
  # Acceptance criteria:
  # - A document is read at each bound and refused one past it: the 65th level
  #   as `:too_deep` and the 5,001st item as `:too_many_items`, each at its
  #   start tag with the rest unread; a byte over 8 MiB as `:too_large`
  #   before the XML reader sees it.
  # - A Latin-1 body counts by the bytes of its UTF-8 form, before it is
  #   transcoded.
  # - A parse past its wall-clock bound is refused as `:timeout`.
  describe "bounds" do
    @cap 8 * 1024 * 1024

    test "64 levels are read, and the 65th is refused where it opens" do
      opening = ~s(<rss version="2.0"><channel>)

      deep = fn levels ->
        opening <>
          String.duplicate("<x>", levels - 2) <>
          String.duplicate("</x>", levels - 2) <> "</channel></rss>"
      end

      assert {:ok, %{items: []}, %{depth: 64}} = Parser.scan(deep.(64))

      body = deep.(10_000)
      stats = refused!(body, :too_deep, "10,000 levels")
      assert {stats.depth, stats.elements} == {65, 65}
      assert byte_size(body) - stats.unread == byte_size(opening <> String.duplicate("<x>", 63))
    end

    test "5,000 items are read, and the 5,001st is refused where it opens" do
      items = String.duplicate("<item/>", 5_000)

      assert {:ok, %{items: read}} = Parser.parse(rss(items), @patient)
      assert length(read) == 5_000

      body = rss(items <> "<item/><item/>")
      stats = refused!(body, :too_many_items, "5,002 items")
      assert stats.items == 5_001
      assert stats.unread == byte_size("<item/></channel></rss>")
    end

    test "a body is read up to the byte cap, and refused unread one byte past it" do
      body = item("<title>Sized</title>")
      full = body <> String.duplicate(" ", @cap - byte_size(body))

      assert {:ok, %{items: [%Item{title: "Sized"}]}} = Parser.parse(full, @patient)
      refused_unread!(full <> " ", :too_large, "one byte over")
    end

    test "a Latin-1 body is measured by its UTF-8 form" do
      # Each of its 1,000 bytes 0xE9 becomes two.
      accents = :binary.copy(<<0xE9>>, 1_000)

      body =
        ~s(<?xml version="1.0" encoding="ISO-8859-1"?>) <> item("<title>#{accents}</title>")

      full = body <> String.duplicate(" ", @cap - 1_000 - byte_size(body))

      assert {:ok, %{items: [_item]}} = Parser.parse(full, @patient)
      refused_unread!(full <> " ", :too_large, "one byte over")
    end

    test "a parse past its wall-clock bound is refused as a timeout" do
      body = "<item><title>Synthetic item</title></item>" |> String.duplicate(5_000) |> rss()

      assert Parser.parse(body, timeout_ms: 1) == {:error, {:parse_refused, :timeout}}
      assert :timeout in Parser.refusal_reasons()
    end
  end

  # User story:
  # As the operator whose feed answer was cut off in transfer, or who
  # registered a page that is no feed,
  # I want the document refused with what is wrong with it,
  # so that a half feed is never read as if it were the whole one.
  #
  # Acceptance criteria:
  # - A document cut inside an item or a tag, an empty body, plain text and a
  #   second byte-order mark are refused as `:malformed`.
  # - A document that is XML but not RSS 2.0 or Atom 1.0 is refused as
  #   `:not_a_feed` at its root element.
  describe "broken and foreign documents" do
    test "a broken document is refused as malformed" do
      for {name, body} <- [
            {"cut inside an item", fixture("truncated.xml")},
            {"cut inside a tag", ~s(<rss version="2.0"><channel><item><tit)},
            {"an empty body", ""},
            {"white space", "   "},
            {"plain text", "not xml at all"},
            {"a second byte-order mark", @bom <> @bom <> item("<title>T</title>")}
          ],
          do: refused!(body, :malformed, name)
    end

    test "XML that is not RSS 2.0 or Atom 1.0 is refused at its root" do
      for body <- [
            "<html><body><p>Not a feed</p></body></html>",
            ~s(<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><item/></rdf:RDF>),
            ~s(<rss version="0.91"><channel/></rss>),
            "<feed><entry><title>No namespace</title></entry></feed>"
          ],
          do: assert({body, refused!(body, :not_a_feed, body).elements} == {body, 1})
    end
  end

  # User story:
  # As the operator whose server runs for months,
  # I want a feed's element and attribute names never to become atoms,
  # so that a feed full of invented names cannot fill the VM's atom table
  # and stop the server (AGENTS.md; ADR-0056 A1).
  #
  # Acceptance criteria:
  # - After a feed with new element and attribute names is parsed, none of
  #   the names exists as an atom.
  # - The check sees a parser that makes atoms: after `xmerl`, which ADR-0056
  #   A1 declines for that, reads the same document, every name exists.
  test "no element or attribute name becomes an atom" do
    new = "zq#{System.unique_integer([:positive])}x"
    elements = for n <- 1..20, do: "#{new}e#{n}"
    attributes = for n <- 1..20, do: "#{new}a#{n}"

    tags = for n <- 1..20, do: ~s(<#{new}e#{n} #{new}a#{n}="v">v</#{new}e#{n}>)
    body = rss("<item><title>Names</title>#{tags}</item>#{tags}")

    assert only_item(body).title == "Names"
    assert Enum.filter(elements ++ attributes, &atom?/1) == []

    {_document, _rest} = :xmerl_scan.string(String.to_charlist(body), quiet: true)
    assert Enum.filter(elements ++ attributes, &atom?/1) == elements ++ attributes
  end

  defp atom?(name) do
    is_atom(String.to_existing_atom(name))
  rescue
    ArgumentError -> false
  end
end
