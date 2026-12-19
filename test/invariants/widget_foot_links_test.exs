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
  # - Since the closing act (finding 4): the label is read in the frame's
  #   own tag only, and a link in the footer's warning line, inside a
  #   `<:foot>` or `<:scope>` block, or passed as an `action_href:`
  #   keyword is held to the same register.
  # - Since Sprint 42 T2 (ADR-0062's amendment of 2026-12-17, point 3): a
  #   link in a widget's body that is named for where it leads (an `<a>`
  #   or a `<.link>` whose label is a msgid ending in „→“) is held to the
  #   same register, as `{file, "body", msgids}`: „Abrechnung erfassen →“
  #   stands in „Erfasste Abrechnungen“' body, not in its foot. A row's
  #   link to its security, named by the security, is no such link.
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
  # A link in the footer's slots or passed as a keyword is registered as
  # {file, "<:warning" | "<:foot" | "<:scope" | "action_href:", msgids};
  # none is today (the closing act's finding 4 found none in the code). A
  # link in a widget's body as {file, "body", msgids} (Sprint 42 T2).
  @registered %{
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", ["Edit targets →"]} =>
      "the plan editor „Soll-Plan“ on the classification's page, for the tree and the view " <>
        "the widget measures (/classifications/:id?view=…&form=plan): the form that changes " <>
        "the targets the drift is measured against, and makes the first plan; on a built-in " <>
        "tree, which has no editor, the note in the editor's place that names the API and " <>
        "the agent as the doors that write its plan (S42 closing act, lens 2 F5)",
    {"lib/portfolixir_web/live/dashboard/widgets/own_rules.ex", ["Edit rules →"]} =>
      "Risk's rule editor: a form that adds, changes and deletes the own rules the widget measures",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_list.ex", ["New snapshot →"]} =>
      "the Snapshots page with its form „Neuer Snapshot“ open (/snapshots?form=new): the " <>
        "form that stores a new snapshot",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshots.ex", ["Compare →", "New snapshot →"]} =>
      "Snapshots' comparison with the latest snapshot picked, a form that picks another to " <>
        "compare; with no snapshot yet, the page with its form „Neuer Snapshot“ open " <>
        "(/snapshots?form=new), the form that stores the first",
    {"lib/portfolixir_web/live/dashboard_live.ex", ["Check securities →"]} =>
      "the securities list filtered to the held ones: a worklist where each finding is fixed",
    # --- S42 T2 begin ---
    # The links in a widget's body, read since Sprint 42 T2. The one that
    # leads to Wealth was there before: the scan found it when it began to
    # read a body. A second, the total's „Details →“, was drawn by no
    # caller; Sprint 42 L3's walk found it on no dashboard, and it went.
    {"lib/portfolixir_web/live/dashboard/widgets/data_notes.ex", "body",
     ["Sync exchange rates on Wealth →"]} =>
      "Wealth's remedy „Wechselkurse synchronisieren“, a write that fetches and stores " <>
        "exchange rates",
    {"lib/portfolixir_web/live/dashboard/widgets/tax_budget.ex", "body",
     ["Record a new statement →"]} =>
      "the Tax page with its statement form open for the widget's taxpayer and year " <>
        "(/tax?form=statement): the form that records the statement the stale budget lacks",
    {"lib/portfolixir_web/live/dashboard/widgets/tax_statements.ex", "body",
     ["Record a statement →"]} =>
      "the Tax page with its statement form open for the widget's taxpayer and year " <>
        "(/tax?form=statement): the form that records a statement",
    {"lib/portfolixir_web/live/dashboard/widgets/tax_statements.ex", "body",
     ["Record an allowance order →"]} =>
      "the Tax page with its allowance-order form open for the widget's taxpayer and year " <>
        "(/tax?form=order): the form that stores an allowance order",
    {"lib/portfolixir_web/live/dashboard/widgets/tax_statements.ex", ["Edit statements →"]} =>
      "the Tax page for the widget's taxpayer and year, where a statement is corrected and " <>
        "deleted from its row's menu and the stored allowance orders stand: forms a widget, " <>
        "one read, cannot hold"
    # --- S42 T2 end ---
  }

  test "a widget passes a foot link only where it is registered with its reason" do
    offenders = offenders(found())

    assert offenders == [],
           "A widget's foot leads to another screen (ADR-0062, addition of 2026-12-15, " <>
             "point 7): remove the link, the widget's full size shows more, or register " <>
             "it here with its reason if it leads to a form or a worklist:\n" <>
             Enum.join(offenders, "\n")
  end

  test "every registered foot link still occurs" do
    links = found()

    stale =
      for {link, _why} <- @registered, link not in links, do: describe(link)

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

  # The closing act of Sprint 41 (group F correctness lens, finding 4):
  # the scan read a label from anywhere after the link, and it read only
  # the frame's link attribute.
  # - A link whose label spans lines takes its own label, not the next
  #   one-line label further down (a registered one).
  # - A link whose frame names no label is found with none, never with a
  #   later frame's.
  # - A link in the footer's warning line (`<:warning href= link=>`), a
  #   `<.link>` or `<a href>` inside `<:foot>` or `<:scope>`, and an
  #   `action_href:` keyword in a spread map are each found with their
  #   label.
  test "the scan reads a label in its own frame only, and links in the foot's slots" do
    source = ~S'''
    <Widget.frame
      id="new"
      action_href="/portfolio"
      action_label={
        gettext("In Wealth →")
      }
    >
    ...
    <Widget.frame id="bare" action_href="/elsewhere">
    <Widget.frame
      id="dq"
      action_href="/securities?holding=held"
      action_label={gettext("Check securities →")}
    >
    <Widget.frame id="w">
      <:warning href="/portfolio" link={gettext("In Wealth →")}>x</:warning>
      <:foot><.link navigate="/risk"><%= gettext("Full view →") %></.link></:foot>
      <:scope :if={@ready}><span><%= gettext("A view") %></span> <a href="/snapshots">
        <%= gettext("To the snapshots →") %></a></:scope>
      <:foot :if={@hidden > 0}><span><%= gettext("more") %></span></:foot>
      <:warning role="apart"><%= gettext("apart") %></:warning>
    </Widget.frame>
    <Widget.frame id="k" {%{action_href: "/risk", action_label: gettext("Full view →")}}>
    '''

    assert foot_links(source) == [["In Wealth →"], [], ["Check securities →"]]

    assert slot_links(source) == [
             {"<:warning", ["In Wealth →"]},
             {"<:foot", ["Full view →"]},
             {"<:scope", ["To the snapshots →"]},
             {"action_href:", ["Full view →"]}
           ]

    # Every one of them reaches the gate's list of offenders: none is
    # registered, a link with no label included.
    assert source |> links("x.ex") |> offenders() |> length() == 7
  end

  # Sprint 42 T2: the scan reads a widget's body too.
  # - An `<a href>` and a `<.link navigate>`/`patch` in the body whose
  #   label is a msgid ending in „→“ are each found with their msgids
  #   (the tag's own, an `aria-label`'s included, and its content's).
  # - A link whose label is no such msgid (a row's link named by its
  #   security, a „→“ in plain text) is not.
  # - A link inside `<:warning>`, `<:foot>` or `<:scope>` is found once,
  #   as the slot's, never again as the body's.
  # - Each reaches the offenders unless registered.
  test "the scan reads the links in a widget's body named for where they lead" do
    source = ~S'''
    <Widget.frame id="t" item={@item} title="x">
      <p><a href="/tax?form=statement"><%= gettext("Record a statement →") %></a></p>
      <.link
        navigate={@href}
        aria-label={gettext("Details in Wealth →")}
      ><%= gettext("Details →") %></.link>
      <.link patch="/tax?form=order">
        <%= gettext("Record an allowance order →") %>
      </.link>
      <a href={"/securities/" <> to_string(@id)}><%= @security.name %></a>
      <a href="/elsewhere">Plain →</a>
      <.link navigate="/x"><%= gettext("A heading") %></.link>
      <:foot><a href="/risk"><%= gettext("Full view →") %></a></:foot>
    </Widget.frame>
    '''

    assert body_links(source) == [
             ["Record a statement →"],
             ["Details in Wealth →", "Details →"],
             ["Record an allowance order →"]
           ]

    assert slot_links(source) == [{"<:foot", ["Full view →"]}]
    assert source |> links("x.ex") |> offenders() |> length() == 4
  end

  defp found, do: Enum.flat_map(@sources, &links(File.read!(&1), &1)) |> Enum.uniq()

  # A frame's link as `{file, labels}`, a slot's or a keyword's as
  # `{file, where, labels}`, the shapes `@registered` takes.
  defp links(source, path) do
    Enum.map(foot_links(source), &{path, &1}) ++
      Enum.map(slot_links(source), fn {where, labels} -> {path, where, labels} end) ++
      Enum.map(body_links(source), &{path, "body", &1})
  end

  defp offenders(links),
    do: for(link <- links, not Map.has_key?(@registered, link), do: describe(link))

  defp describe({path, labels}), do: "#{path}: #{inspect(labels)}"
  defp describe({path, where, labels}), do: "#{path}: #{where} #{inspect(labels)}"

  # Each attribute that passes a foot link (`action_href=` or the name it
  # had, `full_href=`), with the msgids of the label its own frame's tag
  # passes (`action_label=`), none where that tag names no label: a label
  # further down belongs to another frame (the closing act's finding 4).
  @href ~r/(?<![\w@.:])(?:action|full)_href=/
  @label ~r/(?<![\w@.:])(?:action|full)_label=/
  @msgid ~r/gettext\("((?:[^"\\]|\\.)*)"\)/

  defp foot_links(source) do
    for [{at, _length}] <- Regex.scan(@href, source, return: :index) do
      case enclosing_tag(source, at) do
        {start, stop} -> source |> binary_part(start, stop - start) |> label()
        nil -> []
      end
    end
  end

  # The msgids of the label a tag passes: a `{…}` expression read to its
  # closing brace however many lines it spans, or a literal string.
  defp label(tag) do
    case Regex.run(@label, tag, return: :index) do
      [{at, length}] ->
        case binary_part(tag, at + length, byte_size(tag) - at - length) do
          "{" <> _rest = value -> msgids(binary_part(value, 0, group_end(value, 0, 0, false)))
          "\"" <> rest -> rest |> String.split("\"", parts: 2) |> Enum.take(1)
          _other -> []
        end

      nil ->
        []
    end
  end

  # Every other way a widget's foot could lead elsewhere (finding 4): a
  # link attribute (`href=`, `navigate=`, `patch=`, the warning line's
  # `link=`) inside a `<:warning>`, `<:foot>` or `<:scope>` block, and an
  # `action_href:` keyword (a frame's attributes passed as a map). Each
  # with the msgids of its tag (a `<.link>`'s or `<a>`'s content
  # included), or, for a keyword, of the map or list that holds it.
  @slot ~r/<:(warning|foot|scope)(?![\w-])/
  @link_attribute ~r/(?<![\w@.:-])(?:href|navigate|patch|link)=/
  @keyword ~r/(?<![\w@.:])action_href:\s/

  defp slot_links(source) do
    slots =
      for [{at, _length}, {name_at, name_length}] <- Regex.scan(@slot, source, return: :index),
          name = binary_part(source, name_at, name_length),
          {block_start, block} = slot_block(source, at, name),
          tag_at <- link_tags(block),
          uniq: true do
        {"<:" <> name, block_start + tag_at}
      end
      |> Enum.map(fn {where, tag_at} -> {tag_at, {where, tag_labels(source, tag_at)}} end)

    keywords =
      for [{at, _length}] <- Regex.scan(@keyword, source, return: :index) do
        {at, {"action_href:", source |> enclosing_group(at) |> msgids()}}
      end

    (slots ++ keywords) |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
  end

  # The links in a widget's body named for where they lead (Sprint 42
  # T2): each `<a>` or `<.link>` with a link attribute whose msgids (its
  # tag's and its content's) hold one ending in „→“, outside the foot's
  # slots, whose links `slot_links/1` reads. Each as its msgids.
  @link_tag ~r/<(?:a|\.link)(?![\w.:-])/

  defp body_links(source) do
    slots =
      for [{at, _length}, {name_at, name_length}] <- Regex.scan(@slot, source, return: :index) do
        {start, block} = slot_block(source, at, binary_part(source, name_at, name_length))
        start..(start + byte_size(block))
      end

    for [{at, _length}] <- Regex.scan(@link_tag, source, return: :index),
        not Enum.any?(slots, &(at in &1)),
        tag_end = tag_end(source, at),
        is_integer(tag_end),
        Regex.match?(@link_attribute, binary_part(source, at, tag_end - at)),
        labels = tag_labels(source, at),
        Enum.any?(labels, &String.ends_with?(&1, "→")),
        do: labels
  end

  # A slot's block, from its `<:name` to its `</:name>` (or its own tag
  # where it closes itself), with its offset in `source`.
  defp slot_block(source, at, name) do
    stop = tag_end(source, at) || byte_size(source)
    tag = binary_part(source, at, stop - at)
    rest = binary_part(source, stop, byte_size(source) - stop)

    block_stop =
      cond do
        String.ends_with?(tag, "/>") -> stop
        match = :binary.match(rest, "</:" <> name <> ">") -> stop + elem(match, 0)
        true -> byte_size(source)
      end

    {at, binary_part(source, at, block_stop - at)}
  end

  # The offsets, in `block`, of the tags that hold a link attribute.
  defp link_tags(block) do
    for [{at, _length}] <- Regex.scan(@link_attribute, block, return: :index),
        {start, _stop} <- [enclosing_tag(block, at)],
        uniq: true,
        do: start
  end

  # The msgids of the tag at `at`, with its content where it is a
  # `<.link>` or an `<a>`.
  defp tag_labels(source, at) do
    stop = tag_end(source, at) || byte_size(source)
    tag = binary_part(source, at, stop - at)
    rest = binary_part(source, stop, byte_size(source) - stop)

    content =
      with [_all, name] <- Regex.run(~r/^<(\.link|a)(?![\w.:-])/, tag),
           false <- String.ends_with?(tag, "/>"),
           {close, _length} <- :binary.match(rest, "</" <> name <> ">") do
        binary_part(rest, 0, close)
      else
        _none -> ""
      end

    msgids(tag <> content)
  end

  defp msgids(text), do: @msgid |> Regex.scan(text, capture: :all_but_first) |> List.flatten()

  # The tag that holds the byte at `at`: `{start, stop}` from its `<` to
  # after its closing `>`, read past `{…}` expressions and quoted values;
  # nil where the nearest tag before it has closed.
  @tag_start ~r/<[A-Za-z.:][\w.:-]*/

  defp enclosing_tag(source, at) do
    with [_ | _] = starts <- Regex.scan(@tag_start, binary_part(source, 0, at), return: :index),
         [{start, _length}] = List.last(starts),
         stop when is_integer(stop) and stop > at <- tag_end(source, start) do
      {start, stop}
    else
      _none -> nil
    end
  end

  defp tag_end(source, start) do
    case scan_tag(binary_part(source, start, byte_size(source) - start), 0, 0, nil) do
      nil -> nil
      length -> start + length
    end
  end

  # The length up to and including the tag's closing `>`: braces counted,
  # a quoted value (at the tag's level or inside an expression) skipped.
  defp scan_tag(<<>>, _offset, _depth, _quote), do: nil

  defp scan_tag(<<"\\", _c, rest::binary>>, i, d, q) when q != nil,
    do: scan_tag(rest, i + 2, d, q)

  defp scan_tag(<<"\"", rest::binary>>, i, d, nil), do: scan_tag(rest, i + 1, d, "\"")
  defp scan_tag(<<"\"", rest::binary>>, i, d, "\""), do: scan_tag(rest, i + 1, d, nil)
  defp scan_tag(<<_c, rest::binary>>, i, d, q) when q != nil, do: scan_tag(rest, i + 1, d, q)
  defp scan_tag(<<"{", rest::binary>>, i, d, nil), do: scan_tag(rest, i + 1, d + 1, nil)
  defp scan_tag(<<"}", rest::binary>>, i, d, nil), do: scan_tag(rest, i + 1, max(d - 1, 0), nil)
  defp scan_tag(<<">", _rest::binary>>, i, 0, nil), do: i + 1
  defp scan_tag(<<_c, rest::binary>>, i, d, nil), do: scan_tag(rest, i + 1, d, nil)

  # The length of the `{…}` group `value` starts with, to its closing
  # brace, strings skipped.
  defp group_end(<<>>, i, _depth, _string), do: i
  defp group_end(<<"\\", _c, rest::binary>>, i, d, true), do: group_end(rest, i + 2, d, true)
  defp group_end(<<"\"", rest::binary>>, i, d, string), do: group_end(rest, i + 1, d, not string)
  defp group_end(<<_c, rest::binary>>, i, d, true), do: group_end(rest, i + 1, d, true)
  defp group_end(<<"{", rest::binary>>, i, d, false), do: group_end(rest, i + 1, d + 1, false)
  defp group_end(<<"}", _rest::binary>>, i, 1, false), do: i + 1
  defp group_end(<<"}", rest::binary>>, i, d, false), do: group_end(rest, i + 1, d - 1, false)
  defp group_end(<<_c, rest::binary>>, i, d, false), do: group_end(rest, i + 1, d, false)

  # The map, list or call that holds the keyword at `at`: from its
  # unclosed opener before it to the closer that matches it; the line
  # where none holds it.
  defp enclosing_group(source, at) do
    before = binary_part(source, 0, at)

    case opener(before |> :binary.bin_to_list() |> Enum.reverse(), at - 1, 0) do
      nil ->
        line_start = before |> :binary.matches("\n") |> List.last({-1, 1}) |> elem(0)
        rest = binary_part(source, at, byte_size(source) - at)
        line = rest |> String.split("\n", parts: 2) |> hd()
        binary_part(source, line_start + 1, at - line_start - 1) <> line

      open ->
        rest = binary_part(source, open, byte_size(source) - open)
        binary_part(rest, 0, closer(rest, 0, 0))
    end
  end

  defp opener([], _i, _depth), do: nil
  defp opener([c | _rest], i, 0) when c in ~c"{[(", do: i
  defp opener([c | rest], i, d) when c in ~c"{[(", do: opener(rest, i - 1, d - 1)
  defp opener([c | rest], i, d) when c in ~c"}])", do: opener(rest, i - 1, d + 1)
  defp opener([_c | rest], i, d), do: opener(rest, i - 1, d)

  defp closer(<<>>, i, _depth), do: i
  defp closer(<<c, rest::binary>>, i, d) when c in ~c"{[(", do: closer(rest, i + 1, d + 1)
  defp closer(<<c, _rest::binary>>, i, 1) when c in ~c"}])", do: i + 1
  defp closer(<<c, rest::binary>>, i, d) when c in ~c"}])", do: closer(rest, i + 1, d - 1)
  defp closer(<<_c, rest::binary>>, i, d), do: closer(rest, i + 1, d)
end
