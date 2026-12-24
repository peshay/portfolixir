defmodule PortfolixirWeb.Components.SectionInfoTest do
  # `AppShell.section_info/1`, the section's ⓘ of board
  # `ux-design-2026-11-01-sprint22/01-i1` ① (I1, #1351): a section's method
  # sentences leave the page and sit in one ⓘ beside its heading. Where it
  # stands and how wide it opens is measured in
  # `test/browser/info_tips_placement_test.exs`.
  use ExUnit.Case, async: true
  @moduletag :sweep

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias Portfolixir.LibSource
  alias PortfolixirWeb.AppShell

  @web "lib/portfolixir_web/"

  # The ⓘ written by hand into a heading, each by its data-role: a defect of
  # the page, since the heading is then named "Views About views". One that
  # leaves its heading leaves this list, and none joins it.
  @still_in_heading [
    {"live/buckets_live.ex", "views-info"},
    {"live/buckets_live.ex", "buckets-info"},
    {"live/securities_live.ex", "classification-info"},
    {"live/snapshots_live.ex", "snapshots-info"}
  ]

  # User story (#1351, board 01 ①):
  # As the operator reading a section,
  # I want its method sentences behind one ⓘ beside its heading,
  # so that the section reads as its figures and its basis, and the method
  # is one tap away.
  #
  # Acceptance criteria:
  # - The ⓘ is the house `details.metric-tooltip`, inline, with the section
  #   modifier: a summary "ⓘ" named "About this section" and one
  #   `p[role="tooltip"]` holding one method sentence per line (`<br>`
  #   between lines, none before the first).
  test "a section's ⓘ holds its method sentences, one per line" do
    assigns = %{}

    html =
      rendered_to_string(~H"""
      <AppShell.section_info>
        <:line>Contribution = end value − start value</:line>
        <:line>start value: the close of the day before the period</:line>
      </AppShell.section_info>
      """)

    tip =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(
        "details.metric-tooltip.metric-tooltip--inline.metric-tooltip--section[data-role='section-info']"
      )

    assert Enum.count(tip) == 1

    assert tip |> LazyHTML.query("summary[aria-label='About this section']") |> LazyHTML.text() ==
             "ⓘ"

    panel = LazyHTML.query(tip, "p[role='tooltip']")
    assert Enum.count(LazyHTML.query(panel, "br")) == 1

    # The <br> is the line break; text() joins the lines without one.
    assert panel |> LazyHTML.text() |> String.replace(~r/\s+/u, " ") |> String.trim() ==
             "Contribution = end value − start valuestart value: the close of the day before the period"
  end

  # User story (the test review, G-137):
  # As the operator who moves through a page by its headings,
  # I want a heading to hold its words and never an ⓘ,
  # so that a screen reader names the section and does not read its method
  # sentences as the section's name.
  #
  # Acceptance criteria:
  # - No heading (h1 to h6) and no summary of a template in lib/portfolixir_web/
  #   holds a `<details>` or a component that draws an ⓘ, itself or through
  #   another component. A slot is read where its page fills it, not in the
  #   component that places it.
  # - The ⓘ that still stand in their heading are named above.
  test "an ⓘ stands beside its heading, never in it" do
    for {what, template, held} <- [
          {"beside the heading",
           ~S|<div><h2>News</h2><AppShell.section_info><:line>x</:line></AppShell.section_info></div>|,
           []},
          {"an icon in a summary", ~S|<summary><AppShell.icon name={:eye} /> More</summary>|, []},
          {"named in a comment", ~S|<h2><%!-- <AppShell.section_info> --%>News</h2>|, []},
          {"in the heading",
           ~S|<h2 id="news">News <AppShell.section_info><:line>x</:line></AppShell.section_info></h2>|,
           ["section_info"]},
          {"written out in the heading",
           ~S|<h3>Lots <details class="metric-tooltip" data-role="lots-info"><summary>ⓘ</summary></details></h3>|,
           ["lots-info"]},
          {"in a summary",
           ~S|<details><summary>More <AppShell.section_info :if={@more} /></summary></details>|,
           ["section_info"]},
          {"through a component of the page", ~S|<h2>News <.about /></h2>|, ["about"]}
        ] do
      probe = """
      defmodule Probe do
        def page(assigns), do: ~H[#{template}]
        defp about(assigns), do: ~H[<AppShell.section_info><:line>x</:line></AppShell.section_info>]
      end
      """

      app_shell = {"app_shell", LibSource.read!(@web <> "components/app_shell.ex")}

      assert {what, in_headings([app_shell, {"probe", probe}])} ==
               {what, Enum.map(held, &{"probe", &1})}
    end

    sources =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          do: {String.replace_prefix(path, @web, ""), LibSource.read!(path)}

    assert Enum.sort(in_headings(sources)) == Enum.sort(@still_in_heading),
           "an ⓘ stands beside its heading, both in a div.section-title"
  end

  # What the headings and summaries of the sources hold that draws an ⓘ. HEEx
  # refuses a tag left open and a heading holds no heading, so the next closing
  # tag of its name is a heading's own.
  defp in_headings(sources) do
    components =
      for {path, source} <- sources,
          {name, _head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
          template = template(body),
          template != "",
          do: {path, Atom.to_string(name), template}

    marks = marks(components, [])

    for {path, _name, template} <- components,
        [heading, _tag] <- Regex.scan(~r/<(h[1-6]|summary)\b.*?<\/\1>/s, template),
        held <- written_out(heading) ++ Enum.filter(calls(heading), &(&1 in marks)),
        do: {path, held}
  end

  # The components that draw an ⓘ, by name: those that write its class and,
  # round after round, those that call one of them.
  defp marks(components, known) do
    found =
      for {_path, name, template} <- components,
          template =~ "metric-tooltip" or Enum.any?(calls(template), &(&1 in known)),
          uniq: true,
          do: name

    if found == known, do: known, else: marks(components, found)
  end

  defp calls(template) do
    for [_tag, name] <- Regex.scan(~r/<[\w.]*\.(\w+)/, template), do: name
  end

  defp written_out(heading) do
    for [tag] <- Regex.scan(~r/<details\b[^>]*/, heading) do
      case Regex.run(~r/data-role="([^"]+)"/, tag) do
        [_attribute, role] -> role
        nil -> "details"
      end
    end
  end

  # The text of a function's templates, without their comments.
  defp template(body) do
    {_body, texts} =
      Macro.prewalk(body, [], fn
        {:sigil_H, _, [{:<<>>, _, [text]}, _]} = node, texts -> {node, [text | texts]}
        node, texts -> {node, texts}
      end)

    texts |> Enum.reverse() |> Enum.join("\n") |> String.replace(~r/<%!--.*?--%>/s, "")
  end
end
