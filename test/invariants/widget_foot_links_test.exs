defmodule Portfolixir.Invariants.WidgetFootLinksTest do
  use ExUnit.Case, async: true

  # User story (Sprint 41 F4; idea I67; ADR-0062's amendment of
  # 2026-12-13, the addition of 2026-12-15, point 7; board 04 A):
  # As the owner who wants a widget to stand for itself,
  # I want a gate that refuses a widget's foot link unless it is registered
  # here with its reason,
  # so that no kind leads to another screen's view of what it draws again,
  # and the links that stay lead to a form or a worklist, each named for
  # what is done there.
  #
  # Acceptance criteria:
  # - Every foot link a widget passes its frame (`Widget.frame/1`'s
  #   `action_href`, before Sprint 41 `full_href`), in the dashboard's page
  #   and its widget modules, is registered below by its file and its
  #   label's msgids, or fails the test naming it.
  # - A registered link that no longer occurs fails too, so the list never
  #   outlives the code it excuses.
  # - The scan's own attack: a frame passing an unregistered link, under
  #   either attribute name, is found with its label; an attribute that is
  #   only read (`@item.full_href`, `:if={@action_href}`) is not a link
  #   passed.
  #
  # Source: the recut of the Sprint 41 plan (2026-12-15): 25 places passed
  # a foot link, 20 to another screen's view („Ganze Ansicht →“, „In
  # Vermögen →“, „Alle Fenster →“, „Alle Trades →“, „Wertpapiere →“).

  @sources [
    "lib/portfolixir_web/live/dashboard_live.ex"
    | Path.wildcard("lib/portfolixir_web/live/dashboard/**/*.ex")
  ]

  # {file, the label's msgids} => why the foot may lead there: a form or a
  # worklist, what a widget, which is one read, cannot do (ADR-0062 §1).
  @registered %{
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", ["Edit targets →"]} =>
      "Wealth's target editor: a form that changes the targets the drift is measured against",
    {"lib/portfolixir_web/live/dashboard/widgets/own_rules.ex", ["Edit rules →"]} =>
      "Risk's rule editor: a form that adds, changes and deletes the own rules the widget measures",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_list.ex", ["New snapshot →"]} =>
      "Snapshots' „Stand einfrieren“: the form that stores a new snapshot",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshots.ex", ["Compare →", "New snapshot →"]} =>
      "Snapshots' comparison with the latest snapshot picked, a form that picks another to " <>
        "compare; with no snapshot yet, the form that stores the first",
    {"lib/portfolixir_web/live/dashboard_live.ex", ["Check securities →"]} =>
      "the securities list filtered to the held ones: a worklist where each finding is fixed"
  }

  test "a widget passes a foot link only where it is registered with its reason" do
    offenders =
      for {path, labels} <- found(), not Map.has_key?(@registered, {path, labels}) do
        "#{path}: #{inspect(labels)}"
      end

    assert offenders == [],
           "A widget's foot leads to another screen (ADR-0062, addition of 2026-12-15, " <>
             "point 7): remove the link, the widget's full size shows more, or register " <>
             "it here with its reason if it leads to a form or a worklist:\n" <>
             Enum.join(offenders, "\n")
  end

  test "every registered foot link still occurs" do
    links = found()

    stale =
      for {{path, labels}, _why} <- @registered, {path, labels} not in links do
        "#{path}: #{inspect(labels)}"
      end

    assert stale == [], "Registered foot links that no longer occur:\n" <> Enum.join(stale, "\n")
  end

  test "the scan finds a foot link passed under either name, and nothing only read" do
    source = ~S'''
    <Widget.frame
      id="x"
      action_href="/elsewhere"
      action_label={gettext("Full view →")}
    >
    <Widget.frame id="y" full_href={@href} full_label={if @a, do: gettext("A →"), else: gettext("B →")}>
    <a :if={@action_href} href={@action_href}><%= @action_label %></a>
    <.link patch={@item.full_href} />
    '''

    assert foot_links(source) == [["Full view →"], ["A →", "B →"]]
    assert length(found()) >= length(Map.keys(@registered))
  end

  defp found do
    for path <- @sources, labels <- foot_links(File.read!(path)), uniq: true, do: {path, labels}
  end

  # Each attribute that passes a foot link (`action_href=` or the name it
  # had, `full_href=`), with the msgids of the label passed after it.
  @href ~r/(?<![\w@.:])(?:action|full)_href=/
  @label ~r/(?<![\w@.:])(?:action|full)_label=\{(.*)\}/
  @msgid ~r/gettext\("((?:[^"\\]|\\.)*)"\)/

  defp foot_links(source) do
    for [{at, _length}] <- Regex.scan(@href, source, return: :index) do
      rest = binary_part(source, at, byte_size(source) - at)

      case Regex.run(@label, rest, capture: :all_but_first) do
        [expression] ->
          @msgid |> Regex.scan(expression, capture: :all_but_first) |> List.flatten()

        nil ->
          []
      end
    end
  end
end
