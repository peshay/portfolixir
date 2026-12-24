defmodule Portfolixir.Invariants.CssStatusRegionTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Stylesheet
  alias PortfolixirWeb.TemplateTree

  # #1119 (the Sprint 20 plan's D-4): an empty status region waiting for its
  # note leaves the flow with `position: absolute`, the idiom app.css already
  # uses for the page result slot in a section's grid, instead of
  # `display: none`, which takes it out of the accessibility tree.
  # `test/browser/shared_components_test.exs` measures the regions of the
  # pages it opens; this gate reads the stylesheet and every template, so a
  # region no walk opens is held as well.

  # Live regions the scan must find: a plain class, one a template sets with a
  # `data-role` or an id beside it, one on a page title.
  @known ~w(merge-region booking-delete__region wealth-card-status category-result-excluded-region
            dashboard-period-menu__say tax-budget__notes topbar-page)

  # Rules that hide a part by its tag, where the part around it holds no live
  # region of that tag.
  @no_region_there %{
    ".topbar-page p" => "the line under a page's title, itself inside the region",
    ".metric-tooltip:not([open]) p" => "the sentence of a tip that is closed",
    ".widget__foot > span:empty" => "a foot's basis line, which a widget may leave out",
    ".dashboard-widget.widget--s.is-editing > .widget__foot > span" =>
      "a foot's basis line, in whose place the editor's buttons stand"
  }

  # User story (the dashboard's period menu, #1119's rule for every region):
  # As an operator using a screen reader,
  # I want the first sentence after a star, a save or a delete in the period
  # menu announced, the refusal "The quick choice holds at most 6 periods."
  # among them,
  # so that I hear what the press did, which a region that enters the
  # accessibility tree together with its sentence does not promise.
  #
  # Acceptance criteria:
  # - No rule hides (`display: none`, `visibility: hidden`) an element that a
  #   template gives `role="status"`, `role="alert"` or `aria-live`, whether it
  #   names it by a class, an id, an attribute or its tag, and on whatever
  #   condition: one that holds while the region is empty is the defect.
  # - No template puts `hidden` on one.
  test "no live region is hidden while it waits for its first sentence" do
    regions =
      "lib/portfolixir_web/**/*.ex" |> Path.wildcard() |> Enum.flat_map(&regions(File.read!(&1)))

    # The scan sees what it polices.
    for class <- @known do
      assert Enum.any?(regions, &(class in TemplateTree.classes(&1))),
             "the scan misses the live region .#{class}"
    end

    assert for(%{attrs: %{"hidden" => _}} = region <- regions, do: region.raw) == []

    # Take an empty region out of the flow with `position: absolute` instead.
    assert_registry(
      hiding(Stylesheet.css(), regions),
      @no_region_there,
      "rules that hide a live region, so its first sentence comes unannounced"
    )
  end

  test "the scan refuses each way to hide a live region (attack cases)" do
    regions =
      regions(~S'''
      defmodule Page do
        def page(assigns) do
          ~H"""
          <p :if={@a > 1} class="say" role="status"><%= @say %></p>
          <div id={"x-#{@id}-say"} class={["note", @note && "is-shown"]} aria-live="polite"></div>
          <section class="late" data-role="late-say" role={if @result == :error, do: "alert"}></section>
          <p class="quiet" aria-live="off" data-role="status"></p>
          """
        end
      end
      ''')

    assert regions |> Enum.flat_map(&TemplateTree.classes/1) |> Enum.uniq() |> Enum.sort() ==
             ~w(is-shown late note say)

    for selector <- [
          ".say:empty",
          ".menu > .say:empty",
          "p.say:empty",
          ".other, .note:empty",
          ":is(.say, .other):empty",
          ".late:not(:has(> *))",
          ".note:not(.is-shown)",
          ".say",
          "#x-page-say:empty",
          "[role=status]:empty",
          ~s(.page [role="alert"]:empty),
          "div[aria-live]:empty",
          ~s([data-role="late-say"]:empty),
          ".menu > p:empty",
          ".menu > :empty"
        ] do
      assert [_ | _] = hiding("#{selector} { display: none; }", regions), selector
      assert [_ | _] = hiding("#{selector} {visibility:hidden}", regions), selector
      assert hiding("#{selector} { position: absolute; }", regions) == [], selector
    end

    assert [_] = hiding("@media (x) { .say:empty { display: none; } }", regions)

    # A rule for its neighbour, for a part of it or for another element.
    for selector <- [
          ".say:empty + .hint",
          ".say-more:empty",
          "span.say:empty",
          ".row:not(:has(> .say))",
          ".quiet:empty",
          ".say::before",
          "#x-page-title:empty",
          ~s([data-role="status"]:empty)
        ] do
      assert hiding("#{selector} { display: none; }", regions) == [], selector
    end
  end

  # The live regions of a source's templates.
  defp regions(source) do
    for {_function, tags} <- TemplateTree.templates(source),
        {_id, %{attrs: attrs} = tag} <- tags,
        "#{attrs["role"]}" =~ ~r/\b(status|alert)\b/ or attrs["aria-live"] not in [nil, "off"],
        do: tag
  end

  # The selectors of `css` that hide an element one of `regions` may be.
  defp hiding(css, regions) do
    for {selectors, body} <- Stylesheet.rules(css),
        body =~ ~r/display:\s*none|visibility:\s*hidden/,
        selector <- String.split(selectors, ~r/\s*,\s*(?![^()]*\))/),
        # What the rule styles: the last part, its `:has()` and `:not()`
        # arguments naming other elements.
        styled = selector |> String.split(~r/[\s>+~]+(?![^()\[\]]*[)\]])/) |> List.last(),
        not (styled =~ "::"),
        named <- spelled_out(String.replace(styled, ~r/:(?:has|not)(\((?>[^()]+|(?1))*\))/, "")),
        Enum.any?(regions, &named_by?(&1, named)),
        uniq: true,
        do: selector
  end

  # `:is(.a, .b):empty` as `.a:empty` and `.b:empty`.
  defp spelled_out(part) do
    case Regex.run(~r/:(?:is|where)\(([^()]*)\)/, part) do
      [list, parts] -> for one <- String.split(parts, ","), do: String.replace(part, list, one)
      nil -> [part]
    end
  end

  # Whether each tag, class, id and attribute `part` names is the region's.
  defp named_by?(%{attrs: attrs} = region, part) do
    ~r/(?<![\w:-])[a-z][\w-]*|[.#][\w-]+|\[[^\]]+\]/
    |> Regex.scan(part)
    |> Enum.all?(fn
      ["." <> class] ->
        class in TemplateTree.classes(region)

      ["#" <> id] ->
        id =~ written(attrs["id"])

      ["[" <> attribute] ->
        [name | value] = String.split(attribute, ~r/[~|^$*]?="?|"?\]/, trim: true)
        attrs[name] != nil and Enum.all?(value, &("#{attrs[name]}" =~ &1))

      [tag] ->
        tag == region.tag
    end)
  end

  # What an id may read, a `#{...}` in it standing for anything.
  defp written(nil), do: ~r/\A(?!)/

  defp written(id) do
    id
    |> String.replace(~r/\A\{"|"\}\z/, "")
    |> String.replace(~r/#\{.*?\}/, "*")
    |> Regex.escape()
    |> String.replace("\\*", ".*")
    |> then(&~r/\A#{&1}\z/)
  end
end
