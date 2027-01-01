defmodule PortfolixirWeb.Components.DataNoteClampTest do
  # The clamped data note of board `ux-design-2026-11-01-sprint22/01-i1` ③
  # (I1, #1351, pick Q1): a note's text clamps to two lines (three under
  # 560 px) with „mehr“ only where the text is cut, and its remedy control
  # stays visible under the clamp. Here is the markup; the lines, the button
  # and its hook are measured in `test/browser/data_note_clamp_test.exs`.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.AppShell

  defp query(html, selector), do: html |> LazyHTML.from_fragment() |> LazyHTML.query(selector)

  # User story (#1351, board 01 ③; Q1 corrections 1 and 2):
  # As the operator reading a page's data notes,
  # I want each note cut to two lines with "more" where it is cut, and its
  # remedy button still in view,
  # so that the notes stop filling the page while what they count and what
  # fixes them stay visible.
  #
  # Acceptance criteria:
  # - A clamped note (`clamp`) carries `data-note--clamped` and the
  #   `NoteClamp` hook (so it needs its `id`); its text sits in
  #   `.data-note__text#<id>-text`, its remedy (`:actions`) in
  #   `.data-note__actions` after the text, never inside the clamp.
  # - The "more" button follows the body: `button.link-button.data-note__more`,
  #   `hidden` until the client measures a cut, `aria-expanded="false"`,
  #   `aria-controls` naming the text, with "more" and "less" for the hook to
  #   write as its label (the server renders the button empty).
  # - A note without `clamp` renders as before: no text wrapper, no button.
  test "a clamped note cuts its text, keeps its remedy visible and offers more" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <AppShell.data_note severity={:attention} id="dq-missing-fx" data-role="dq-missing-fx" clamp>
        Two held positions are missing from the totals: Alpha Inc (33.00 USD).
        <:actions><button type="button" phx-click="sync_rates">Sync exchange rates</button></:actions>
      </AppShell.data_note>
      """)

    note =
      "div#dq-missing-fx.data-note.data-note--attention.data-note--clamped[phx-hook='NoteClamp']"

    assert Enum.count(query(html, note)) == 1

    text = query(html, note <> " > .data-note__body > .data-note__text#dq-missing-fx-text")
    assert LazyHTML.text(text) =~ "missing from the totals: Alpha Inc"
    assert Enum.empty?(LazyHTML.query(text, "button"))

    assert html
           |> query(
             note <> " > .data-note__body > .data-note__text + .data-note__actions > button"
           )
           |> LazyHTML.text() ==
             "Sync exchange rates"

    more =
      query(
        html,
        note <>
          " > .data-note__body + button.link-button.data-note__more[type='button'][hidden][aria-expanded='false'][aria-controls='dq-missing-fx-text'][data-more='more'][data-less='less']"
      )

    # The hook writes the label; the server's button is empty, so the
    # note's text is its sentence alone.
    assert Enum.count(more) == 1
    assert more |> LazyHTML.text() |> String.trim() == ""

    plain =
      rendered_to_string(~H"""
      <AppShell.data_note severity={:note}>A plain note.</AppShell.data_note>
      """)

    assert Enum.empty?(query(plain, ".data-note__text, .data-note__more, [phx-hook]"))
  end

  # User story (Sprint 22 closing act, coverage of #1351's guard):
  # As the maintainer placing a clamped note,
  # I want a clamped note without an id refused at render,
  # so that no note ships whose NoteClamp hook cannot mount (a hook needs an
  # id) and whose "more" names no text.
  #
  # Acceptance criteria:
  # - Rendering `clamp` without `id` raises ArgumentError naming the hook.
  test "a clamped note without an id is refused" do
    assigns = %{}

    assert_raise ArgumentError, ~r/needs an id for its NoteClamp hook/, fn ->
      rendered_to_string(~H"""
      <AppShell.data_note severity={:note} clamp>An unnamed note.</AppShell.data_note>
      """)
    end
  end
end
