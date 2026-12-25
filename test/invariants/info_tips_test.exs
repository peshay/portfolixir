defmodule Portfolixir.Invariants.InfoTipsTest do
  # Every ⓘ is the one element the client script serves. How a panel is placed,
  # closed and given the focus back is measured in
  # test/browser/info_tips_placement_test.exs and info_tips_click_away_test.exs,
  # on the ⓘ those walks open; this gate says that each other one is the same.
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # User story (#1336, #1342; C1, the owner's report of 2026-11-02):
  # As the operator reading a page full of ⓘ,
  # I want each ⓘ to open the same way, wherever it stands,
  # so that no panel leaves the window, and Escape or a click elsewhere closes
  # the one I have read.
  #
  # Acceptance criteria:
  # - An ⓘ is drawn in the summary of a `details.metric-tooltip`, the element
  #   the script places and closes, and nowhere else.
  test "every ⓘ is the summary of a metric tooltip" do
    marks =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          {function, line, served?} <- marks(LibSource.read!(path)),
          do: {"#{path}:#{line} in #{function}", served?}

    assert marks != []
    assert for({where, false} <- marks, do: where) == []
  end

  test "an ⓘ is found in any element, and known by its class" do
    for {markup, served} <- [
          {~s(<details class="metric-tooltip"><summary aria-label="Info">ⓘ</summary><p></p></details>),
           [true]},
          {~s(<details class={["metric-tooltip", @wide && "is-wide"]}><summary>ⓘ <b>Gain</b></summary></details>),
           [true]},
          {~s(<details class="benchmark-info"><summary>ⓘ</summary><p>Savings plan</p></details>),
           [false]},
          {~s(<details class="benchmark-info"><summary><%= "ⓘ" %></summary></details>), [false]},
          {~s[<details class="benchmark-info"><summary><%= gettext("ⓘ Gain") %></summary></details>],
           [false]},
          {~s(<details class="metric-tooltip"><summary><span>ⓘ</span></summary></details>),
           [true]},
          {~s(<button class="metric-tooltip" title="Savings plan">ⓘ</button>), [false]},
          {~s(<div class="metric-tooltip"><summary>ⓘ</summary></div>), [false]},
          {~s[<p><%= gettext("The method is behind the chart's own ⓘ.") %></p>], []}
        ] do
      source = "def view(assigns) do\n  ~H\"\"\"\n  #{markup}\n  \"\"\"\nend\n"
      assert {markup, for({_, _, served?} <- marks(source), do: served?)} == {markup, served}
    end
  end

  # Each ⓘ the templates of a source draw: its function, its line, and whether
  # it is the summary of a metric tooltip. A script speaks of an ⓘ, and draws
  # none.
  defp marks(source) do
    for {function, tags} <- TemplateTree.templates(source),
        {_id, tag} <- tags,
        {:text, text} <- tag.children,
        mark?(text),
        around = [tag | TemplateTree.ancestors(tag, tags)],
        not Enum.any?(around, &(&1.tag == "script")),
        do: {function, tag.line, served?(around)}
  end

  # An expression draws one with the text that begins with it; a sentence may
  # speak of an ⓘ.
  defp mark?("<%" <> expression), do: expression =~ ~r/"\s*ⓘ/
  defp mark?(text), do: text =~ "ⓘ"

  defp served?(around) do
    around
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.any?(fn [inner, outer] ->
      inner.tag == "summary" and outer.tag == "details" and
        "metric-tooltip" in TemplateTree.classes(outer)
    end)
  end
end
