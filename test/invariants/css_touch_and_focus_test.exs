defmodule Portfolixir.Invariants.CssTouchAndFocusTest do
  use ExUnit.Case, async: true

  # Sprint 18 plan U4, pick H6 (board
  # ux-design-2026-10-02/06-touch-focus): the touch targets UX-DR6 asks for
  # under a coarse pointer, and the 2 px accent focus ring DESIGN.md → Colors
  # gives every control. The rules are CSS only, so the stylesheet is what
  # these tests read.

  @css File.read!("priv/static/app.css")

  # User story (#1033; board 06, H6.2 and H6.2b, rule ②):
  # As the operator on a phone or a tablet,
  # I want every icon button — each dialog's close button and each toolbar
  # icon — to be a 44 px target, and on the desktop the 30 px square it is
  # drawn as,
  # so that I can hit "close" with a thumb, and a close button beside a long
  # title does not shrink to a sliver.
  #
  # Acceptance criteria:
  # - `.icon-button` is the 30 × 30 it declares: `min-height: 0` beats the
  #   base `button { min-height: 34px }`, which made every <button> of the
  #   class 30 × 34 while an <a> of the class stayed 30 × 30.
  # - It never shrinks beside a title that wraps (`flex: none`).
  # - Under a coarse pointer the class takes a 44 px minimum width and
  #   height — on the class, not per dialog: UX-DR6's call-site table lists
  #   the class itself as uncovered.
  # - The dialog heads keep a gap between the title and the close button.
  # - The release dialog's three rules, which the class rule subsumes, are
  #   gone, and so is the detail head's ID rule for its two icon buttons.
  test "an icon button is 30 × 30 on the desktop and a 44 px target on touch" do
    icon = block(".icon-button")

    assert icon =~ ~r/width:\s*30px;/
    assert icon =~ ~r/\n\s*height:\s*30px;/
    assert icon =~ ~r/min-height:\s*0;/
    assert icon =~ ~r/flex:\s*none;/

    assert @css =~
             ~r/@media \(pointer: coarse\) \{\s*\.icon-button \{\s*min-width: 44px;\s*min-height: 44px;\s*\}\s*\}/

    assert block(".modal-head") =~ ~r/gap:\s*var\(--space-2\);/
    assert block(".filter-sheet__head") =~ ~r/gap:\s*var\(--space-2\);/

    refute @css =~ ".quote-release-dialog .modal-head",
           "the release dialog's head rules are subsumed by the class rule"

    refute @css =~ "#detail-pane-fullscreen-toggle",
           "the detail head's two icon buttons take the floor from the class"
  end

  # User story (#1013; board 06, H6.1, pick A, rule ①):
  # As the operator on a phone reading a data note,
  # I want its remedy ("Freigeben…", "Neue Abrechnung erfassen", "Kurse
  # aktualisieren") to be a 44 px target where it stands in the sentence,
  # so that I can tap it with a thumb, and the note does not reflow to make
  # room for it.
  #
  # Acceptance criteria:
  # - Under a coarse pointer a `.link-button` inside a note's body gains
  #   13 px of block padding — (44 − 18) / 2, the note's 12 px × 1.5 line —
  #   and gives the same 13 px back as a negative block margin, so its line
  #   stays 18 px and no note changes height (the `.positions-toggle`
  #   technique).
  # - The box grows only in the block direction, so beside the inline
  #   result's dismiss (H6.4), the other 44 px target in the release result,
  #   the two never overlap.
  # - On the desktop nothing changes: `.link-button` keeps no padding and no
  #   floor (F26).
  test "a remedy inside a data note is a 44 px target on touch, and its line stays" do
    {_selectors, rule} = remedy_rule()

    assert rule =~ ~r/padding-block:\s*13px;/
    assert rule =~ ~r/margin-block:\s*-13px;/
    refute rule =~ ~r/(padding|margin)(-inline|-left|-right)?:/
    refute rule =~ ~r/min-height/

    link = block(".link-button")
    assert link =~ ~r/padding:\s*0;/
    assert link =~ ~r/min-height:\s*0;/
  end

  # User story (#330, closing act on U7, finding 5; board
  # ux-review-2026-10-03/04-bond-repairs, B4):
  # As the operator on a phone reading a bond whose master data is not
  # entered,
  # I want its remedy "Anleihedaten erfassen…" to be a 44 px target where it
  # stands in the sentence,
  # so that I can open the dialog with a thumb, and the sentence does not
  # reflow to make room for it.
  #
  # Acceptance criteria:
  # - The bond block's empty-state remedy is one more selector of the H6.1
  #   rule, scoped to that remedy: its sentence (`.detail-tab-empty`, 13 px
  #   on the 1.4 line) is 18 px high, as a note's line is, so the rule's
  #   13 px fit it unchanged.
  # - No `.link-button` beyond the named remedies is reached: the rule names
  #   the note's remedy, the bond block's and the three U1 holders below,
  #   nothing broader.
  test "the bond block's empty-state remedy is a 44 px target on touch" do
    {selectors, rule} = remedy_rule()

    assert selectors == [
             ".data-note__body .link-button",
             ".bond-strip .detail-tab-empty .link-button",
             ".form-help .link-button",
             ".alert-warning .link-button",
             ".alert-error .link-button"
           ]

    assert rule =~ ~r/padding-block:\s*13px;/
    assert rule =~ ~r/margin-block:\s*-13px;/
  end

  # User story (U1, #912; the closing act, R9; board
  # ux-review-2026-10-03/02-delete-dialog-repairs):
  # As the operator on a phone in the notes-only drawer or in "Record split",
  # I want "Delete…", "Delete split…" and "Delete the booked split…" to be
  # 44 px targets where they stand, and on the keyboard to draw the accent
  # ring every control draws,
  # so that the remedy a limit carries is as reachable as the note's.
  #
  # Acceptance criteria:
  # - The coarse rule of the data note's remedy (H6.1) also takes a
  #   `.link-button` inside `.form-help`, `.alert-warning` and `.alert-error`:
  #   13 px of block padding given back as a negative block margin, so the
  #   line keeps its height.
  # - On keyboard focus the three draw `outline: 2px solid` in the accent
  #   with a 2 px offset, not the browser's 1 px ring.
  test "a remedy in a help line or a split wizard's alert is a 44 px target with the accent ring" do
    [_, list, body] =
      Regex.run(
        ~r/@media \(pointer: coarse\) \{\s*(\.data-note__body \.link-button[^{]*)\{([^}]*)\}\s*\}/,
        @css
      ) || flunk("no coarse rule for the remedies")

    for holder <- ~w(.form-help .alert-warning .alert-error) do
      assert list =~ "#{holder} .link-button", "#{holder}'s remedy has no 44 px floor"
    end

    assert body =~ ~r/padding-block:\s*13px;/
    assert body =~ ~r/margin-block:\s*-13px;/

    [_, ring] =
      Regex.run(
        ~r/\n\.form-help \.link-button:focus-visible,\s*\.alert-warning \.link-button:focus-visible,\s*\.alert-error \.link-button:focus-visible \{([^}]*)\}/,
        @css
      ) || flunk("no focus ring for the remedies")

    assert ring =~ ~r/outline:\s*2px solid var\(--color-accent\);/
    assert ring =~ ~r/outline-offset:\s*2px;/
  end

  # User story (I23; the closing act's design critic, D5):
  # As the operator moving through the stacked chart by keyboard,
  # I want a legend row's drill link and the breadcrumb's links to show the
  # house focus ring,
  # so that I see where I am, as on every other control.
  #
  # Acceptance criteria:
  # - `.stack-legend__drill:focus-visible`, `.stack-crumbs a:focus-visible`
  #   and the breadcrumb's current item, which takes the focus after a
  #   drill (`.stack-crumbs [aria-current]:focus-visible`), are in the
  #   shared text-like controls' rule: `outline: 2px solid` in the accent,
  #   at a 2 px offset.
  test "the stack's drill links and breadcrumb draw the 2 px accent focus ring" do
    rule =
      ~r/\n((?:[^{}\n]+,\n)*[^{}\n]+) \{([^}]*)\}/
      |> Regex.scan(@css)
      |> Enum.find(fn [_, selectors, _body] ->
        selectors =~ ".stack-legend__drill:focus-visible"
      end) ||
        flunk("no focus rule for the stack's drill links")

    [_, selectors, body] = rule

    for selector <- [
          ".stack-legend__drill:focus-visible",
          ".stack-crumbs a:focus-visible",
          ".stack-crumbs [aria-current]:focus-visible",
          ".link-button:focus-visible"
        ] do
      assert selectors =~ selector
    end

    assert body =~ ~r/outline:\s*2px solid var\(--color-accent\);/
    assert body =~ ~r/outline-offset:\s*2px;/
  end

  # User story (FR-55, board 04; the closing act's design critic of Sprint
  # 28, D4):
  # As the operator reaching the version at the menu's foot by keyboard or
  # by thumb,
  # I want its link to show the house focus ring and to be a 44 px target
  # under a coarse pointer,
  # so that it is a control like every other, not the 41.5 px of a 13 px
  # pad around an 11.5 px line.
  #
  # Acceptance criteria:
  # - `a.sidebar-version__text:focus-visible` is in the shared text-like
  #   controls' rule (2 px accent at a 2 px offset).
  # - Under a coarse pointer its block padding is `(44px - 1lh) / 2`, the
  #   margin the same negated, so the hit area is 44 px whatever the line
  #   height and the line does not move.
  test "the version link draws the house focus ring and is a 44 px target on touch" do
    [_, selectors, body] =
      ~r/\n((?:[^{}\n]+,\n)*[^{}\n]+) \{([^}]*)\}/
      |> Regex.scan(@css)
      |> Enum.find(fn [_, selectors, _body] ->
        selectors =~ ".stack-legend__drill:focus-visible"
      end) || flunk("no shared focus rule")

    assert selectors =~ "a.sidebar-version__text:focus-visible"
    assert body =~ ~r/outline:\s*2px solid var\(--color-accent\);/

    assert @css =~
             ~r/@media \(pointer: coarse\) \{\s*a\.sidebar-version__text \{\s*padding-block: calc\(\(44px - 1lh\) \/ 2\);\s*margin-block: calc\(\(1lh - 44px\) \/ 2\);\s*\}\s*\}/
  end

  # User story (the S42 closing act, lens 4, finding 4, S3):
  # As the operator moving through a dashboard by keyboard,
  # I want the links in a widget's body and foot to show the house focus
  # ring,
  # so that „Abrechnung erfassen →“, „Freistellungsauftrag hinterlegen →“,
  # a call's security and „Abrechnungen bearbeiten →“ show where I am as
  # every other control does, not the browser's `auto 1px` ring.
  #
  # Acceptance criteria:
  # - `.tax-statements__forms > a:focus-visible`,
  #   `.prediction-list-table td.cell-name a:focus-visible` and
  #   `.widget__foot a:focus-visible` are in the shared text-like
  #   controls' rule (2 px accent at a 2 px offset).
  test "a widget's body links and foot link draw the house focus ring" do
    [_, selectors, body] =
      ~r/\n((?:[^{}\n]+,\n)*[^{}\n]+) \{([^}]*)\}/
      |> Regex.scan(@css)
      |> Enum.find(fn [_, selectors, _body] ->
        selectors =~ ".stack-legend__drill:focus-visible"
      end) || flunk("no shared focus rule")

    selectors = String.split(selectors, ",\n")

    for selector <- [
          ".tax-statements__forms > a:focus-visible",
          ".prediction-list-table td.cell-name a:focus-visible",
          ".widget__foot a:focus-visible"
        ] do
      assert selector in selectors, selector
    end

    assert body =~ ~r/outline:\s*2px solid var\(--color-accent\);/
    assert body =~ ~r/outline-offset:\s*2px;/
  end

  # User story (#1033; board 06, H6.3, rule ③):
  # As the operator moving through the Overview by keyboard,
  # I want a row of "Abgeschlossene Trades", "Ziel-Abweichungen" or "Fällig"
  # to show the same 2 px accent ring as the KPI strip above it,
  # so that one page speaks one focus language, and the ring stays visible
  # in the dark theme.
  #
  # Acceptance criteria:
  # - `.attention-item:focus-visible` draws `outline: 2px solid` in the
  #   accent with a 2 px offset and the small radius — the form
  #   `.stat--link`, `.filter-chip` and `.row-actions__kebab` carry.
  # - One rule for all three cards: they share the class.
  test "an attention row draws the 2 px accent focus ring" do
    ring = block(".attention-item:focus-visible")

    assert ring =~ ~r/outline:\s*2px solid var\(--color-accent\);/
    assert ring =~ ~r/outline-offset:\s*2px;/
    assert ring =~ ~r/border-radius:\s*var\(--radius-sm\);/
  end

  # User story (#1033; board 06, H6.4, rule ④):
  # As the operator reading a one-line result ("Kurse aktualisiert."),
  # I want its × to sit on the sentence's line,
  # so that the note is one line high and the severity word stands beside
  # its sentence instead of 8 px above it — and the × stays a 44 px target
  # on touch.
  #
  # Acceptance criteria:
  # - On the desktop the dismiss drops the base button's 34 px floor
  #   (`min-height: 0`, the cause, not the 1.4rem) and is 1rem high, so it
  #   fits the 18 px line; its width, margin and hover stay.
  # - Under a coarse pointer it is 44 × 44 with 14 px of block padding given
  #   back as a negative block margin, so the touch target is 44 px and the
  #   line stays 18 px. Without this half, dropping the floor would shrink
  #   the touch target from 34 to 16 px.
  test "the inline result's dismiss fits its line and keeps a 44 px touch target" do
    dismiss = block(".inline-result__dismiss")

    assert dismiss =~ ~r/min-height:\s*0;/
    assert dismiss =~ ~r/\n\s*height:\s*1rem;/
    assert dismiss =~ ~r/width:\s*1\.4rem;/

    touch =
      case Regex.run(
             ~r/@media \(pointer: coarse\) \{\s*\.inline-result__dismiss \{([^}]*)\}\s*\}/,
             @css
           ) do
        [_, body] -> body
        nil -> flunk("no coarse rule for the inline result's dismiss")
      end

    assert touch =~ ~r/width:\s*44px;/
    assert touch =~ ~r/\n\s*height:\s*44px;/
    assert touch =~ ~r/padding-block:\s*14px;/
    assert touch =~ ~r/margin-block:\s*-14px;/
  end

  # User story (Sprint 28 closing act, ND5; UX-DR6; board 01):
  # As the operator assigning a queue item on a phone,
  # I want the security select to be a 44 px target,
  # so that I can open it with a thumb; it was 34 px.
  #
  # Acceptance criteria:
  # - Under a coarse pointer, `.news-assign select` takes a 44 px minimum
  #   height.
  test "the news queue's security select is a 44 px target on touch" do
    assert @css =~
             ~r/@media \(pointer: coarse\) \{\s*\.news-assign select \{\s*min-height: 44px;\s*\}\s*\}/
  end

  # H6.1's coarse-pointer rule: its selector list and its declarations.
  defp remedy_rule do
    case Regex.run(
           ~r/@media \(pointer: coarse\) \{\s*(\.data-note__body \.link-button[^{]*)\{([^}]*)\}\s*\}/,
           @css
         ) do
      [_, selectors, body] ->
        {selectors |> String.split(",") |> Enum.map(&String.trim/1), body}

      nil ->
        flunk("no coarse rule for a remedy inside a data note")
    end
  end

  defp block(selector) do
    case Regex.run(~r/\n#{Regex.escape(selector)} \{([^}]*)\}/, @css) do
      [_, body] -> body
      nil -> flunk("no top-level rule for #{inspect(selector)}")
    end
  end
end
