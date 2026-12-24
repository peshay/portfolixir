defmodule Portfolixir.Invariants.BusyPlaceholdersTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # The Sprint 28 closing act (browser job): a page shows a placeholder where
  # a figure will land while its load runs, a block skeleton
  # (`.section-skeleton`) or a pending value slot (`.value-slot-pending`).
  # Assistive technology learns that the region is still loading only from
  # `aria-busy`, and so does every browser walk (test/browser/settle.js,
  # `settle`; the privacy walk first), which reads a page and leaves it only
  # once nothing on it is busy. Wealth's stacked chart and its performance chart
  # showed their skeletons without the mark, so the walk read them before their
  # loads landed and left while the bands' task was mid-query, which took the
  # test's shared database connection with it on CI. The placeholders are
  # markup, so the templates are what this test reads.

  @placeholder ~r/\b(section-skeleton|value-slot-pending)\b/

  # An expression in braces, with the braces and the strings it holds.
  @expression ~r/(\{(?:[^{}"]|"(?:[^"\\]|\\.)*"|(?1))*\})/s

  # User story (the Sprint 28 closing act, browser job):
  # As the operator on a screen reader, and as the owner who trusts the
  # privacy walk,
  # I want every placeholder a page shows while a load runs to say it is
  # busy,
  # so that neither I nor the walk take a region for loaded before its
  # figures have landed.
  #
  # Acceptance criteria:
  # - Every element of the web layer's templates whose class names
  #   `section-skeleton` or `value-slot-pending`, as a text or in an expression,
  #   carries `aria-busy="true"`, written out: `true` as an expression renders
  #   the bare attribute, which says nothing to either reader.
  # - Neither class is named anywhere else in the web layer's code, where no
  #   element could be read beside it.
  test "every loading placeholder marks itself busy" do
    unmarked =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          place <- unmarked(LibSource.read!(path)),
          do: "#{path}: #{place}"

    assert unmarked == [],
           "a loading placeholder without aria-busy=\"true\":\n" <> Enum.join(unmarked, "\n")
  end

  test "a placeholder is found however its class is written, and is busy by the text true alone" do
    for {markup, found} <- [
          {~S'<p class="section-skeleton"></p>', true},
          {~S'<p class={["section-skeleton", @wide && "section-skeleton--wide"]}></p>', true},
          {~S'<p :if={is_nil(@card)} class={"value-slot-pending #{if @a, do: "b"}"} />', true},
          {~S'<p class="section-skeleton" aria-busy={is_nil(@card)}></p>', true},
          {~S'<p class="section-skeleton" aria-busy="false"></p>', true},
          {~S'<p class="section-skeleton" aria-busy></p>', true},
          {~S'<p class="section-skeleton" title={~s( aria-busy="true")}></p>', true},
          {~S'<p class="section-skeleton"><span aria-busy="true"></span></p>', true},
          {~S'<p class={@pending} {%{class: "section-skeleton"}}></p>', true},
          {~S'<p class={if @count > 0, do: "section-skeleton"} aria-busy="true"></p>', false},
          {~S'<.slot class="value-slot-pending" aria-busy="true" />', false},
          {~S'<%!-- the section-skeleton stands above --%><p class="card"></p>', false}
        ] do
      source = "defmodule Sample do\n  def render(assigns), do: ~H'''\n  #{markup}\n  '''\nend\n"
      assert unmarked(source) != [] == found, markup
    end

    code = "defmodule Sample do\n  defp pending, do: \"section-skeleton\"\nend\n"
    assert unmarked(code) == ["section-skeleton"]
  end

  # What a source's texts still say of a placeholder once the comments and the
  # busy tags are taken out. An expression keeps the placeholder's name alone,
  # so that what else it holds is no end of the tag and no attribute.
  defp unmarked(source) do
    for text <- source |> LibSource.parse!() |> LibSource.nodes(),
        is_binary(text),
        text =~ @placeholder,
        line <- text |> without_busy_tags() |> String.split("\n"),
        line =~ @placeholder,
        do: String.trim(line)
  end

  defp without_busy_tags(text) do
    text = String.replace(text, ~r/<%!--.*?--%>/s, "")
    text = Regex.replace(@expression, text, &"{#{Regex.run(@placeholder, &1, capture: :first)}}")
    String.replace(text, ~r/<[^<>]*\saria-busy="true"[^<>]*>/, "")
  end
end
