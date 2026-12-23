defmodule PortfolixirWeb.Components.DataNoteFoldTest do
  # The folded notes of board `ux-design-2026-11-01-sprint22/01-i1` ④ (I1,
  # #1351): two or more attention or note items in one block fold into one
  # line with their counts, at the highest folded severity. Problems and
  # notes that name rows left out of a total are never passed to it (Q1,
  # correction 1); its one caller, the data notes of Wealth and of a
  # dashboard, decides which notes fold. Here is the markup; what the open
  # line reads is measured in `test/browser/wealth_polish_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widgets.DataNotes

  defp query(html, selector), do: html |> LazyHTML.from_fragment() |> LazyHTML.query(selector)

  defp squish(nodes),
    do: nodes |> LazyHTML.text() |> String.replace(~r/\s+/u, " ") |> String.trim()

  defp fold(attention, note) do
    assigns = %{attention: attention, note: note}

    rendered_to_string(~H"""
    <AppShell.data_note_fold id="dq-folded" attention={@attention} note={@note}>
      <AppShell.data_note :if={@note > 0} severity={:note} data-role="n1">A note.</AppShell.data_note>
      <AppShell.data_note :for={i <- 1..@attention//1} severity={:attention} data-role={"a#{i}"}>
        An attention.
      </AppShell.data_note>
    </AppShell.data_note_fold>
    """)
  end

  # User story (#1351, board 01 ④):
  # As the operator reading a block of data notes,
  # I want the notes that only qualify a figure folded into one line with
  # their counts,
  # so that the problems and the excluded rows lead and the rest is one tap
  # away.
  #
  # Acceptance criteria:
  # - Two or more items fold: one `details.data-note-group` at the highest
  #   folded severity (`--attention` when any attention item is in it), with
  #   the DisclosureState hook so a patch keeps it open; its summary reads
  #   "1 Attention · 1 Note — Show details", each count with its glyph
  #   (aria-hidden) and word; the notes sit in `.data-note-group__body`.
  # - Notes only: the group is `--note` and the count reads "2 Notes".
  # - One item does not fold: the note renders on its own.
  # - The toggle carries the label of an open fold for the stylesheet
  #   (`data-hide`), "Hide details" in English and „Details ausblenden“ in
  #   German.
  test "two or more notes fold into one line with their counts" do
    html = fold(1, 1)

    group =
      query(
        html,
        "details#dq-folded.data-note-group.data-note-group--attention[data-role='folded-notes'][phx-hook='DisclosureState']"
      )

    assert Enum.count(group) == 1
    assert squish(LazyHTML.query(group, "summary")) == "1 Attention · 1 Note — Show details"

    assert Enum.count(
             LazyHTML.query(
               group,
               "summary .data-note-group__count--attention [aria-hidden='true'] svg"
             )
           ) == 1

    assert Enum.count(LazyHTML.query(group, ".data-note-group__body > .data-note")) == 2

    assigns = %{}

    two_notes =
      rendered_to_string(~H"""
      <AppShell.data_note_fold id="f" note={2}>
        <AppShell.data_note severity={:note}>One.</AppShell.data_note>
        <AppShell.data_note severity={:note}>Two.</AppShell.data_note>
      </AppShell.data_note_fold>
      """)

    note_group = query(two_notes, "details.data-note-group.data-note-group--note")
    assert squish(LazyHTML.query(note_group, "summary")) == "2 Notes — Show details"

    single = fold(1, 0)
    assert Enum.empty?(query(single, "details"))
    assert Enum.count(query(single, ".data-note--attention")) == 1

    assert open_label(fold(1, 1)) == ["Hide details"]

    assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> open_label(fold(1, 1)) end) ==
             ["Details ausblenden"]
  end

  # User story (#1351, board 01 ④; pick Q1, correction 1; UX-DR25):
  # As the operator reading the data notes of Wealth or of a dashboard,
  # I want only the notes that qualify a figure to fold, and their line to
  # count what stands under it,
  # so that I never take two findings for one, and what a total leaves out
  # never waits behind a closed line.
  #
  # Acceptance criteria:
  # - With every finding there is, the fold holds the trade-priced, the
  #   stale and the suspect-date note, and no other; the seven others stand
  #   before it in their order.
  # - Whichever of the three are there, two or more fold and one stands on
  #   its own.
  # - The line counts the attention and the note items it holds.
  test "the page's notes fold when they only qualify a figure, and are counted" do
    everything = findings([:trade, :stale, :suspect])

    # Every kind of finding is in it, one added later too.
    assert for({kind, found} <- everything, found == [] or match?(%{count: 0}, found), do: kind) ==
             []

    unfolded = ~w(dq-negative-holdings dq-two-scales dq-two-scales-reverse dq-implausible-quote
                  dq-no-price dq-missing-fx dq-unvalued-cash)

    for {present, outside, inside, line} <- [
          {[], [], [], []},
          {[:trade], ["dq-trade-priced"], [], []},
          {[:stale], ["dq-stale-priced"], [], []},
          {[:suspect], ["dq-suspect-dates"], [], []},
          {[:trade, :stale], [], ["dq-trade-priced", "dq-stale-priced"],
           ["1 Attention · 1 Note — Show details"]},
          {[:trade, :suspect], [], ["dq-trade-priced", "dq-suspect-dates"],
           ["1 Attention · 1 Note — Show details"]},
          {[:stale, :suspect], [], ["dq-stale-priced", "dq-suspect-dates"],
           ["2 Attention — Show details"]},
          {[:trade, :stale, :suspect], [],
           ["dq-trade-priced", "dq-stale-priced", "dq-suspect-dates"],
           ["2 Attention · 1 Note — Show details"]}
        ] do
      html = render_component(&DataNotes.notes/1, f: findings(present))

      assert {present, roles(html, "[data-role='dq-notes'] > .data-note")} ==
               {present, unfolded ++ outside}

      assert {present, roles(html, "[data-role='folded-notes'] .data-note")} == {present, inside}
      assert {present, html |> query("summary") |> Enum.map(&squish/1)} == {present, line}
    end
  end

  # The findings of a page that holds one of each kind that never folds, and
  # of those that may the ones `present` names.
  defp findings(present) do
    today = Portfolixir.Clock.today()
    position = &Map.merge(position("Held Co."), &1)

    may_fold =
      [
        trade: position.(%{price_source: :trade}),
        stale: position.(%{price_date: Date.add(today, -400)})
      ]
      |> Keyword.take(present)
      |> Keyword.values()

    DataNotes.findings(%{
      valuation: %{
        base_currency: "EUR",
        positions: [
          position.(%{unvalued_reason: :no_price, price_source: nil}),
          position.(%{unvalued_reason: :missing_fx, price_currency: "USD"}) | may_fold
        ],
        cash_balances: [
          %{name: "USD Cash", balance: Decimal.new("500"), currency: "USD", valued: false}
        ]
      },
      analysis: %{suspect_dates: if(:suspect in present, do: [~D[1069-01-01]], else: [])},
      negative: %{
        rows: [
          %{
            security_id: 1,
            security_name: "Doomed Co.",
            depot_name: "Depot",
            quantity: Decimal.new("-4"),
            total_quantity: Decimal.new("-4")
          }
        ]
      },
      two_scales: for(direction <- [:forward, :reverse], do: two_scales(direction)),
      implausible_quotes: [
        %{
          security_id: 1,
          name: "Doubtful Co.",
          kind: "buy",
          date: today,
          price: Decimal.new("10"),
          currency_code: "EUR",
          quote_date: today,
          close: Decimal.new("30"),
          ratio: Decimal.new("3")
        }
      ]
    })
  end

  defp position(name) do
    %{
      security_id: 1,
      security_name: name,
      unvalued_reason: nil,
      price_source: :quote,
      price_date: Portfolixir.Clock.today(),
      latest_price: Decimal.new("10"),
      price_currency: "EUR"
    }
  end

  defp two_scales(direction) do
    %{
      direction: direction,
      security_id: 1,
      name: "Bond",
      effective_asset_class: "bond",
      latest_quote: %{close: Decimal.new("99")},
      last_unit_scale_booking: %{price: Decimal.new("0.99")}
    }
  end

  defp roles(html, selector),
    do: html |> query(selector) |> Enum.flat_map(&LazyHTML.attribute(&1, "data-role"))

  defp open_label(html),
    do: html |> query("summary .data-note-group__toggle") |> LazyHTML.attribute("data-hide")
end
