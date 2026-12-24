defmodule PortfolixirWeb.SecurityNamesTest do
  # The table rows' twin rule (#1057, board
  # `mockups/ux-design-2026-10-04/06-phone-wealth`, pick J6.2 A): one shared
  # function decides, per table, which rows read the same and what tells them
  # apart, so the Positions table and the contribution table cannot drift
  # into two rules. Plain maps in the shape both tables carry; every name and
  # identifier is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias PortfolixirWeb.SecurityNames

  defp row(security_id, name, extra \\ %{}),
    do: Map.merge(%{security_id: security_id, name: name, isin: nil}, extra)

  defp ids(rows), do: rows |> SecurityNames.put_twin_ids(& &1.name) |> Enum.map(& &1.twin_id)

  # User story (#1057, pick J6.2 A; the review of PR γ U4):
  # As the operator reading a table of positions,
  # I want an identifier after a name only where two rows of the table would
  # read the same, whichever depot either sits in,
  # so that the common row stays as quiet as today and a twin says which
  # security it is.
  #
  # Acceptance criteria:
  # - A key one security alone carries gets no identifier; one security held
  #   in two depots is never its own twin.
  # - Twins take the first of the chain ISIN, WKN that is present on every
  #   twin and distinct across them; else each takes its number.
  # - An empty string counts as absent.
  # - Every row of a colliding name is tagged, wherever it sits in the list:
  #   a depot's name is no tie-breaker, because two depots may share one.
  test "twins take their ISIN, else their WKN, else their number, no other row takes any" do
    isin = "XSNAMES00011"
    other = "XSNAMES00029"

    for {case, rows, ids} <- [
          {"two names", [row(1, "Alpha"), row(2, "Beta")], [nil, nil]},
          {"an ISIN each", [row(1, "Twin", %{isin: isin}), row(2, "Twin", %{isin: other})],
           [{:isin, isin}, {:isin, other}]},
          {"one ISIN empty",
           [
             row(1, "Twin", %{isin: isin, wkn: "NAMES1"}),
             row(2, "Twin", %{isin: "", wkn: "NAMES2"})
           ], [{:wkn, "NAMES1"}, {:wkn, "NAMES2"}]},
          {"one WKN", [row(7, "Twin", %{wkn: "NAMES1"}), row(9, "Twin", %{wkn: "NAMES1"})],
           [{:number, 7}, {:number, 9}]},
          {"an ISIN beside a WKN",
           [row(11, "Twin", %{isin: isin}), row(12, "Twin", %{wkn: "NAMES2"})],
           [{:number, 11}, {:number, 12}]},
          # The contribution's payload has no WKN field.
          {"no identifier", [row(3, "Twin"), row(4, "Twin")], [{:number, 3}, {:number, 4}]},
          {"one security twice", [row(5, "Twin"), row(5, "Twin")], [nil, nil]},
          {"a whole table",
           [
             row(1, "Twin", %{depot: "A", isin: isin}),
             row(2, "Solo", %{depot: "A"}),
             row(3, "Twin", %{depot: "B", isin: other}),
             row(4, "Held twice", %{depot: "A", isin: "XSNAMES00037"}),
             row(4, "Held twice", %{depot: "B", isin: "XSNAMES00037"}),
             row(1, "Twin", %{depot: "B", isin: isin})
           ], [{:isin, isin}, nil, {:isin, other}, nil, nil, {:isin, isin}]}
        ] do
      assert {case, ids(rows)} == {case, ids}
    end
  end

  # User story (#1057; the review of PR γ U4 and its closing act):
  # As the operator reading two names that look the same on the screen,
  # I want them to count as twins even where their stored bytes differ,
  # so that a name in decomposed Unicode, with a doubled space the browser
  # collapses, or with a no-break space pasted from a web page still says
  # which security it is.
  #
  # Acceptance criteria:
  # - Names are compared as a reader sees them: Unicode NFC, a no-break, a
  #   figure and a narrow no-break space read as a plain one, and every run
  #   of whitespace one space (HTML collapses it), edges trimmed.
  # - Nothing more is folded: `SecurityResolver.skeleton/1` also lowercases,
  #   applies NFKC and folds Cyrillic and Greek lookalikes, which is
  #   "looks alike to a reader" for the import's at-risk check, not "reads
  #   the same in this table". Case stays significant here.
  test "names that print the same are twins, whatever their bytes" do
    for {name, other, twins?} <- [
          {"M\u00FCller AG", "Mu\u0308ller AG", true},
          {"Juniper Rail AG", "Juniper  Rail AG", true},
          {"Juniper Rail AG", " Juniper\tRail AG ", true},
          {"Lumen Werke AG", "Lumen\u00A0Werke AG", true},
          {"Lumen Werke AG", "Lumen\u2007Werke AG", true},
          {"Lumen Werke AG", "Lumen\u202FWerke AG", true},
          {"Lumen Werke AG", "\u00A0Lumen \u2007 Werke AG\u202F", true},
          {"Lumen Werke AG", "Lumen-Werke AG", false},
          {"Juniper Rail AG", "JUNIPER RAIL AG", false},
          {nil, nil, false},
          {nil, "\u00A0 \u202F", false}
        ] do
      ids = if twins?, do: [{:number, 1}, {:number, 2}], else: [nil, nil]
      assert {name, other, ids([row(1, name), row(2, other)])} == {name, other, ids}

      if twins? or name == nil,
        do: assert({other, SecurityNames.display_key(other)} == {other, name})
    end
  end

  # User story (#1152; ADR-0050's amendment of 2026-10-07, point 6):
  # As the operator picking a security in a dialog or a picker,
  # I want two names that print the same to be told apart there, as the
  # tables tell them apart,
  # so that a decomposed "Müller Werke AG" or a doubled space does not leave
  # two securities reading as one option.
  #
  # Acceptance criteria:
  # - `tags/1` decides by `display_key/1`: names that differ only in Unicode
  #   form (NFC, NFD) or in inner whitespace, a no-break space among it, are
  #   twins and each takes its tag; a label keeps its own stored name.
  # - The tag is the ISIN where every twin has its own, else the ticker, else
  #   the security's number.
  # - Names that differ in letter case stay two names, untagged, as a
  #   picker prints the case.
  # - A picker's tag is a value: no stored name and no guard changes.
  test "a picker's twins are the names that print the same, whatever their bytes" do
    nfd = "Mu\u0308ller Werke AG"

    securities = [
      %{id: 1, name: "M\u00FCller Werke AG", isin: "XSNAMES00011", ticker_symbol: nil},
      %{id: 2, name: nfd, isin: "XSNAMES00029", ticker_symbol: nil},
      %{id: 3, name: "Lumen  Werke AG", isin: nil, ticker_symbol: "LWA"},
      %{id: 4, name: "Lumen\u00A0Werke AG", isin: nil, ticker_symbol: "LWB"},
      %{id: 5, name: "lumen werke ag", isin: nil, ticker_symbol: "LWC"},
      %{id: 6, name: "Twin AG", isin: "XSNAMES00037", ticker_symbol: "TWN"},
      %{id: 7, name: "Twin AG", isin: nil, ticker_symbol: "TWN"}
    ]

    tags = SecurityNames.tags(securities)

    assert tags == %{
             1 => "XSNAMES00011",
             2 => "XSNAMES00029",
             3 => "LWA",
             4 => "LWB",
             6 => "no. 6",
             7 => "no. 7"
           }

    assert SecurityNames.label(tags, Enum.at(securities, 1)) == nfd <> " · XSNAMES00029"
    assert SecurityNames.label(tags, Enum.at(securities, 4)) == "lumen werke ag"
  end

  # User story (#1057, pick J6.2 A, rule ②; the review of PR γ U4):
  # As the operator reading a twin's row, with my eyes or with a screen
  # reader,
  # I want the identifier as a quiet tag after the name that a screen reader
  # names, with a real word break before it,
  # so that it reads as "<name> ISIN <value>" and not as a second name, a
  # bare code or one run-together word.
  #
  # Acceptance criteria:
  # - The identifier renders as `span.twin-id`, preceded by a real space in
  #   the normal flow: the name may wrap before the identifier, and the
  #   text never runs "AGXS…" together.
  # - The value follows a visually hidden "ISIN"/"WKN" and a real space,
  #   both outside the hidden span: a `.visually-hidden` box is absolutely
  #   positioned, so spaces at its edges collapse and cannot separate
  #   anything. The space inside `.twin-id` follows the one before it and
  #   collapses on the screen, so the margin and one word space separate the
  #   identifier visually.
  # - A number needs no label: it reads "no. <id>", with no hidden span.
  # - No identifier renders nothing, not even the space.
  # - The exact HTML is pinned, because a text extraction with a separator
  #   hides whether the spaces are real.
  test "the identifier renders muted after the name with a hidden label" do
    assert render_twin(tag: {:isin, "XSNAMES00011"}) ==
             ~s( <span class="twin-id"><span class="visually-hidden">ISIN</span> XSNAMES00011</span>)

    assert render_twin(tag: {:wkn, "NAMES1"}) ==
             ~s( <span class="twin-id"><span class="visually-hidden">WKN</span> NAMES1</span>)

    assert render_twin(tag: {:number, 42}) == ~s( <span class="twin-id">no. 42</span>)

    assert render_twin(tag: nil) == ""
  end

  # Untrimmed: the leading space is part of what is pinned. A trailing
  # newline from the template would be markup the call sites inherit.
  defp render_twin(assigns), do: render_component(&SecurityNames.twin_id/1, assigns)

  # User story (#1155, Sprint 21 γ8; board 08, N14 = A):
  # As the operator reading a surface whose rows are bookings rather than
  # securities (the history),
  # I want its twins decided by the same rule as the tables,
  # so that a booking's security reads as the Positions table reads it.
  #
  # Acceptance criteria:
  # - `twin_id_map/2` maps each twin's security to its identifier and leaves
  #   a unique name out.
  test "twin_id_map/2 maps only the twins" do
    rows = [
      row(1, "Arbolia Inc.", %{isin: "XSG8TWIN0002", wkn: nil}),
      row(2, "Arbolia Inc.", %{isin: "XSG8TWIN0010", wkn: nil}),
      row(3, "Larkspur Rail AG", %{isin: "XSG8TWIN0028", wkn: nil})
    ]

    assert SecurityNames.twin_id_map(rows, & &1.name) == %{
             1 => {:isin, "XSG8TWIN0002"},
             2 => {:isin, "XSG8TWIN0010"}
           }
  end

  # User story (#1155, Sprint 21 γ8; board 08, N14 = A):
  # As the operator reading my closed trades and my allocation,
  # I want two securities stored under one name told apart there too,
  # so that a payload that carries no ISIN still tags a twin the way the
  # Positions table does.
  #
  # Acceptance criteria:
  # - Each row of a twin carries the identifier the catalog's ISIN and WKN
  #   give it (ISIN, else WKN, else the number), one security on several rows
  #   the same one.
  # - A unique name, a row without a security id (the flat positions' cash
  #   entry) and a row the catalog does not know carry `nil`.
  # - Nothing else of a row changes.
  test "put_catalog_twin_ids/2 tags a twin from the catalog" do
    # This module's own ISINs (#1018: unique instance-wide, async writers).
    [isin_a, isin_b] = ["XSG8TWIN0036", "XSG8TWIN0044"]
    a = create_security!(name: "Arbolia Inc.", ticker: nil, isin: isin_a)
    b = create_security!(name: "Arbolia Inc.", ticker: nil, isin: isin_b)
    c = with_wkn!("Larkspur Rail AG", "G8LRK1")
    d = with_wkn!("Wrenfield Gardens AG", "G8WRN1")
    e = create_security!(name: "Wrenfield Gardens AG", ticker: nil)

    rows = [
      %{security_id: a.id, security_name: "Arbolia Inc.", value: 1},
      %{security_id: b.id, security_name: "Arbolia Inc.", value: 2},
      %{security_id: a.id, security_name: "Arbolia Inc.", value: 3},
      %{security_id: c.id, security_name: "Larkspur Rail AG", value: 4},
      %{security_id: d.id, security_name: "Wrenfield Gardens AG", value: 5},
      %{security_id: e.id, security_name: "Wrenfield Gardens AG", value: 6},
      %{security_id: :cash, security_name: "Cash", value: 7}
    ]

    tagged = SecurityNames.put_catalog_twin_ids(rows, & &1.security_name)

    assert Enum.map(tagged, & &1.twin_id) == [
             {:isin, isin_a},
             {:isin, isin_b},
             {:isin, isin_a},
             nil,
             {:number, d.id},
             {:number, e.id},
             nil
           ]

    assert Enum.map(tagged, &Map.delete(&1, :twin_id)) == rows
  end

  defp with_wkn!(name, wkn) do
    security = create_security!(name: name, ticker: nil)
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), security, %{wkn: wkn})
    security
  end
end
