defmodule Portfolixir.Invariants.InlineResultDismissTest do
  # Wealth's polish list #1366, line R-157 (Sprint 32 W5): the × on a
  # result note sends its dismiss event to the page that draws it
  # (`AppShell.inline_result/1`, `dismiss_event`, „dismiss_result“ by
  # default). A page without a clause for it lets the event fall to its
  # catch-all, and a clause that clears another page's assigns changes
  # nothing either: the × does nothing.
  use ExUnit.Case, async: true

  alias Phoenix.LiveView.Socket
  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # User story (#1366, R-157):
  # As the operator closing a problem note,
  # I want its × to close it on every page that shows one,
  # so that no page keeps a note I dismissed.
  #
  # Acceptance criteria:
  # - On every page that draws `<AppShell.inline_result` the event its notes
  #   send (`dismiss_event`, else „dismiss_result“) empties each assign the
  #   note is drawn from; the page's own clause is run.
  # - The scan reaches the nine pages that draw one (Buckets, Classifications,
  #   Imports, News, Accounts, Risk, Securities, Snapshots, Transactions).
  test "every page that draws a result note clears it on its dismiss event" do
    pages =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          source = LibSource.read!(path),
          notes = notes(source),
          notes != [],
          do: {module(source), notes}

    assert length(pages) == 9, inspect(Keyword.keys(pages))
    assert Enum.flat_map(pages, fn {page, notes} -> kept(page, notes) end) == []
  end

  defmodule Page do
    def handle_event("dismiss_result", _params, socket),
      do: {:noreply, Phoenix.Component.assign(socket, error: nil, success: nil)}

    def handle_event(_event, _params, socket), do: {:noreply, socket}
  end

  test "a note the page's clause does not clear is named" do
    for {what, note, kept} <- [
          {"the assigns the clause clears", "result={page_result(@error, @success)}", []},
          {"an assign of another name", "result={@result}", [:result]},
          {"one of two", "result={@error || @notice}", [:notice]},
          {"an event without a clause", ~S|result={@error} dismiss_event="dismiss_other"|,
           [:error]},
          {"an assign handed to a component", "result={@inner}", [:handed]}
        ] do
      source = """
      defmodule Sample do
        def render(assigns), do: ~H"<.panel inner={@handed} />"
        def panel(assigns) do
          ~H'''
          <AppShell.inline_result id="x" #{note} />
          '''
        end
      end
      """

      assert for({_page, _event, assign} <- kept(Page, notes(source)), do: assign) == kept, what
    end
  end

  # The result notes of a source: the event each sends, and the page's assigns
  # it is drawn from.
  defp notes(source) do
    templates = TemplateTree.templates(source)

    for {function, tags} <- templates,
        {_id, %{tag: "AppShell.inline_result"} = note} <- tags do
      {note.attrs["dismiss_event"] || "dismiss_result",
       page_assigns(note.attrs["result"], function, templates)}
    end
  end

  # The assigns an expression reads; in a component of the source, those its
  # calls hand in.
  defp page_assigns(expression, function, templates) do
    for [name] <- Regex.scan(~r/@(\w+)/, expression, capture: :all_but_first),
        assign <- handed(name, function, templates),
        uniq: true,
        do: assign
  end

  defp handed(name, function, templates) do
    calls =
      for {caller, tags} <- templates,
          {_id, tag} <- tags,
          tag.tag == ".#{function}",
          is_binary(tag.attrs[name]),
          do: {tag.attrs[name], caller}

    case calls do
      [] ->
        [String.to_existing_atom(name)]

      calls ->
        Enum.flat_map(calls, fn {value, caller} -> page_assigns(value, caller, templates) end)
    end
  end

  # `{page, event, assign}` for each assign of a note that is still there after
  # the page has answered the note's event.
  defp kept(page, notes) do
    for {event, assigns} <- notes,
        shown = Map.new([{:__changed__, %{}} | Enum.map(assigns, &{&1, :shown})]),
        {:noreply, socket} = page.handle_event(event, %{}, %Socket{assigns: shown}),
        assign <- assigns,
        socket.assigns[assign] != nil,
        do: {page, event, assign}
  end

  defp module(source) do
    {:defmodule, _, [{:__aliases__, _, path} | _]} = LibSource.parse!(source)
    Module.concat(path)
  end
end
