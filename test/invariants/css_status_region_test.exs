defmodule Portfolixir.Invariants.CssStatusRegionTest do
  use ExUnit.Case, async: true

  # #1119 (the Sprint 20 plan's D-4): an empty status region waiting for its
  # note leaves the flow with `position: absolute`, the idiom app.css already
  # uses for the page result slot in a section's grid, instead of
  # `display: none`, which takes it out of the accessibility tree. The rules
  # are CSS and markup, so the stylesheet and the templates are what this
  # test reads.

  @css File.read!("priv/static/app.css")

  @regions %{
    "merge-region" => [
      "lib/portfolixir_web/live/securities/merge_preview.ex",
      "lib/portfolixir_web/live/portfolio_accounts/merge_preview.ex"
    ],
    "booking-delete__region" => ["lib/portfolixir_web/live/transactions/booking_delete_dialog.ex"],
    "wealth-card-status" => ["lib/portfolixir_web/live/dashboard_live.ex"],
    "category-result-excluded-region" => ["lib/portfolixir_web/live/classifications_live.ex"]
  }

  # A tag with its attributes, whose values may hold `>` and nested braces.
  @tag_pattern ~r/<[a-z][\w-]*((?>[^"{}>]+|"[^"]*"|(\{(?>[^{}"]+|"(?:\\.|[^"\\])*"|(?2))*\}))*)>/

  # The attribute that makes an element a live region; `data-role` is none.
  @live ~r/(?<![\w-])(?:role=(?:"(?:status|alert)"|\{[^}]*"(?:status|alert)")|aria-live=(?!"off"))/

  # User story (#1119):
  # As an operator using a screen reader,
  # I want the Overview's exclusion note, a merge dialog's changed-plan note
  # or refusal, the booking delete's changed-split note and the
  # classification screen's note on the members its result leaves out (the
  # Sprint 20 γ closing act) announced when they arrive,
  # so that I hear them, which a region hidden with `display: none` while
  # empty does not promise: it enters the accessibility tree together with
  # its note.
  #
  # Acceptance criteria:
  # - The empty regions (`.merge-region`, `.booking-delete__region`,
  #   `.wealth-card-status`, `.category-result-excluded-region`) leave the
  #   flow with `position: absolute`, and no rule gives them `display: none`.
  # - The picture is identical: no other rule styles these regions, so the
  #   out-of-flow empty box has no padding, border, background or size and
  #   paints nothing, and as an out-of-flow child it takes no row and no gap
  #   of its container's grid, as before.
  # - Each region is a `role` live region whose markup holds nothing but its
  #   note, no whitespace, so `:empty` holds while there is none (a
  #   `data-role` after its class is allowed).
  # - DESIGN.md prescribes `position: absolute` for the empty region, not
  #   `display: none`.
  test "an empty status region leaves the flow and stays in the accessibility tree" do
    [_, selectors, body] =
      Regex.run(
        ~r/\n((?:\.(?:merge-region|booking-delete__region|wealth-card-status|category-result-excluded-region):empty,?\s*)+)\{([^}]*)\}/,
        @css
      )

    assert selectors |> String.split(~r/[,\s]+/, trim: true) |> Enum.sort() ==
             Enum.sort(for class <- Map.keys(@regions), do: ".#{class}:empty")

    assert String.trim(body) == "position: absolute;"

    for {class, templates} <- @regions do
      # The :empty rule is the only rule that names the region.
      assert length(Regex.scan(~r/\.#{Regex.escape(class)}\b/, @css)) == 1, class

      for template <- templates do
        source = File.read!(template)

        assert source =~
                 ~r/<div (id=(?:"[^"]+"|\{[^}]+\}) )?role="(status|alert)" class="#{class}"( data-role="[^"]+")?><[.A-Z]/,
               "#{template}: the #{class} region holds its note and no whitespace"
      end
    end

    design =
      "_bmad-output/planning-artifacts/design-language/DESIGN.md"
      |> File.read!()
      |> String.replace(~r/\s+/, " ")

    assert design =~ "`.wealth-card-status:empty { position: absolute }`"
    refute design =~ "`.wealth-card-status:empty { display: none }`"
  end

  # User story (the dashboard's period menu, #1119's rule for every region):
  # As an operator using a screen reader,
  # I want the first sentence after a star, a save or a delete in the period
  # menu announced, the refusal "The quick choice holds at most 6 periods."
  # among them,
  # so that I hear what the press did, which a region that enters the
  # accessibility tree together with its sentence does not promise.
  #
  # Acceptance criteria:
  # - No class that a template puts on a `role="status"`, `role="alert"` or
  #   `aria-live` element is hidden (`display: none`, `visibility: hidden`)
  #   while the element is empty, or by a rule of its class alone, which only
  #   a second rule for the filled region would undo.
  # - The period menu's empty region leaves the flow with
  #   `position: absolute`, so it takes no gap in the menu's row.
  test "no live region is hidden while it is empty" do
    classes =
      "lib/portfolixir_web/**/*.ex"
      |> Path.wildcard()
      |> Enum.flat_map(&live_classes(File.read!(&1)))
      |> Enum.uniq()

    # The scan sees what it polices.
    for class <- [
          "dashboard-period-menu__say",
          "tax-budget__notes",
          "topbar-page" | Map.keys(@regions)
        ] do
      assert class in classes, "the scan misses the live region .#{class}"
    end

    hidden = hidden_live_regions(@css, classes)

    assert hidden == [],
           "hidden while empty, so the first sentence enters the accessibility tree " <>
             "with its region, unannounced; take it out of the flow with " <>
             "`position: absolute`: " <> Enum.join(hidden, ", ")

    assert @css =~ ~r/\.dashboard-period-menu__say:empty\s*\{\s*position: absolute;\s*\}/
  end

  test "the scan refuses each way to hide an empty live region (attack cases)" do
    template = ~S"""
    <p :if={@a > 1} class="say" role="status"><%= @say %></p>
    <div id={"x-#{@id}"} class={["note", @note && "is-shown"]} aria-live="polite"></div>
    <p class="late" role={if @result == :error, do: "alert"}></p>
    <p class="quiet" aria-live="off" data-role="status"></p>
    """

    classes = live_classes(template)
    assert Enum.sort(classes) == ["is-shown", "late", "note", "say"]

    for selector <- [
          ".say:empty",
          ".menu > .say:empty",
          "p.say:empty",
          ".other, .note:empty",
          ":is(.say, .other):empty",
          ".late:not(:has(> *))",
          ".say"
        ] do
      assert [_ | _] = hidden_live_regions("#{selector} { display: none; }", classes), selector
      assert [_ | _] = hidden_live_regions("#{selector} {visibility:hidden}", classes), selector
      assert hidden_live_regions("#{selector} { position: absolute; }", classes) == [], selector
    end

    assert [_] = hidden_live_regions("@media (x) { .say:empty { display: none; } }", classes)

    # A rule for the filled region, for its neighbour or for another class.
    for selector <- [
          ".say:not(:empty)",
          ".say:empty + .hint",
          ".say-more:empty",
          ".row:not(:has(> .say))",
          ".quiet:empty"
        ] do
      assert hidden_live_regions("#{selector} { display: none; }", classes) == [], selector
    end
  end

  # The classes a template puts on its live regions, a conditional one too.
  defp live_classes(source) do
    for [_tag, attributes | _] <- Regex.scan(@tag_pattern, source),
        attributes =~ @live,
        [_, value] <-
          Regex.scan(~r/(?<![\w-])class=("[^"]*"|\{.*?\}(?=\s|$))/s, attributes),
        [_, literal] <- Regex.scan(~r/"([^"]*)"/, value),
        class <- String.split(literal),
        do: class
  end

  # The selectors of `css` that hide an element of one of `classes` while it
  # is empty: by an emptiness condition on it, or by its class alone.
  defp hidden_live_regions(css, classes) do
    css = String.replace(css, ~r{/\*.*?\*/}s, "")

    for [_, selectors, body] <- Regex.scan(~r/([^{}@;]+)\{([^{}]*)\}/, css),
        body =~ ~r/display:\s*none|visibility:\s*hidden/,
        selector <- String.split(selectors, ~r/,(?![^()]*\))/),
        selector = String.trim(selector),
        # What the rule styles: the last part, its `:has()` and `:not()`
        # arguments naming other elements.
        styled = selector |> String.split(~r/[\s>+~]+(?![^()]*\))/) |> List.last(),
        named = String.replace(styled, ~r/:(?:has|not)(\((?>[^()]+|(?1))*\))/, ""),
        class <- classes,
        named =~ ~r/\.#{Regex.escape(class)}(?![\w-])/,
        selector == ".#{class}" or
          String.replace(styled, ":not(:empty)", "") =~ ~r/:empty|:not\(:has\(/,
        uniq: true,
        do: selector
  end
end
