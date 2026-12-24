defmodule Portfolixir.Invariants.DestructiveConfirmationsTest do
  # Issue #765: a control that takes something away asks first. That the
  # question is asked, and that "no" stops the click, is measured in
  # `test/browser/shared_components_test.exs`.
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions

  alias Portfolixir.LibSource
  alias Portfolixir.SourceValues
  alias PortfolixirWeb.TemplateTree

  # The words by which an event or a label says that something goes.
  @taking ~w(delete remove unassign unname retire reset discard drop erase revoke forget)

  @opens "opens the delete dialog, which asks"
  @in_dialog "a button of the dialog that asks, under its question"
  @refused "closes the dialog that says why nothing is deleted"
  @shown "what the list shows, nothing stored"

  # The controls of that name without a question of their own, by file and event.
  @no_question_here %{
    {"buckets_live.ex", "ask_delete_view"} => @opens,
    {"classifications_live.ex", "ask_delete_category"} => @opens,
    {"classifications_live.ex", "ask_delete_classification"} => @opens,
    {"dashboard_live.ex", "ask_delete_dashboard"} => @opens,
    {"split_wizard_dialog.ex", "delete_booked_split"} => @opens,
    {"transaction_management_live.ex", "ask_delete"} => @opens,
    {"booking_delete_dialog.ex", "cancel_delete"} => @in_dialog,
    {"booking_delete_dialog.ex", "confirm_delete"} => @in_dialog,
    {"delete_preview_dialog.ex", "cancel_delete_preview"} => @in_dialog,
    {"delete_preview_dialog.ex", "confirm_delete_preview"} => @in_dialog,
    {"delete_preview_dialog.ex", "recheck_delete_preview"} => @in_dialog,
    {"portfolio_accounts_live.ex", "close_delete_blocked"} => @refused,
    {"row_context_menu.ex", "close_delete_blocked"} => @refused,
    {"securities_live.ex", "remove_dq"} => @shown,
    {"securities_live.ex", "remove_filter"} => @shown,
    {"securities_live.ex", "reset_filters"} => @shown,
    {"transaction_management_live.ex", "reset_filters"} => @shown,
    {"dashboard_live.ex", "edit_reset"} => "the layout being edited, not the stored one",
    {"widget.ex", "edit_remove"} =>
      "a widget off the layout being edited, which Undo brings back",
    {"logo_override_dialog.ex", "Remove"} => "the file chosen for the upload, nothing stored",
    {"imports_live.ex", "reset"} => "the preview of a file, of which nothing is booked",
    {"portfolio_accounts_live.ex", "remove_bucket"} =>
      "a tag off an account, put back in the picker beside it",
    {"row_context_menu.ex", "row_action retire"} =>
      "nothing goes: the same entry puts the security back in use"
  }

  # User story:
  # As the operator,
  # I want a delete, a bulk unassign or a logo removal to ask once before it happens,
  # so that a mis-click on an unauthenticated screen cannot remove a record silently.
  #
  # Acceptance criteria:
  # - Every control of a template whose event, action or label says it deletes,
  #   removes, unassigns, retires or resets carries data-confirm on the same
  #   element, or is registered with what asks in its place.
  # - No control's question depends on a condition, so no state switches the ask
  #   off (security review 2026-10-12, H17): each value data-confirm can take, in
  #   a function of the module too, is a sentence.
  test "every control that takes something away asks, or is known by who asks" do
    found =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          {control, line, question} <- controls(LibSource.read!(path)),
          do: {Path.basename(path), control, line, question}

    open = for {file, control, line, :sometimes} <- found, do: "#{file}:#{line} #{control}"
    assert open == [], "a question that can be missing:\n" <> Enum.join(open, "\n")

    for({file, control, _line, :none} <- found, do: {file, control})
    |> assert_registry(@no_question_here, "controls that take something away and do not ask")
  end

  test "a control without its question is found, whatever says that it takes away" do
    for {what, markup, expected} <- [
          {"an event's name", ~S|<button phx-click="delete_rule">Go</button>|,
           [{"delete_rule", :none}]},
          {"a component's event", ~S|<.item phx-click="retire" />|, [{"retire", :none}]},
          {"an event built in place", ~S|<a phx-click={JS.push("crash_unname")}>Go</a>|,
           [{~S|{JS.push("crash_unname")}|, :none}]},
          {"an action's name", ~S|<button phx-click="row_action" phx-value-action="delete" />|,
           [{"row_action delete", :none}]},
          {"a label alone",
           ~S|<button data-pick><b><%= gettext("Unassign the rest") %></b></button>|,
           [{"Unassign", :none}]},
          {"an icon's name",
           ~S|<button phx-click="go" aria-label={gettext("Remove %{name}", name: @name)}>×</button>|,
           [{"Remove", :none}]},
          {"a form's event", ~S|<form phx-submit="remove_all"></form>|, [{"remove_all", :none}]},
          {"a question", ~S|<button phx-click="delete" data-confirm={gettext("Delete?")} />|,
           [{"delete", :asked}]},
          {"a question of the module's own",
           ~S|<button phx-click="delete" data-confirm={question(@kind)} />|,
           [{"delete", :asked}]},
          {"a condition", ~S|<button phx-click="delete" data-confirm={@open and "Delete?"} />|,
           [{"delete", :sometimes}]},
          {"a condition without its other side",
           ~S|<button phx-click="delete" data-confirm={if @open, do: gettext("Delete?")} />|,
           [{"delete", :sometimes}]},
          {"a condition in a function of the module",
           ~S|<button phx-click="delete" data-confirm={maybe(@kind)} />|,
           [{"delete", :sometimes}]},
          {"an empty question", ~S|<button phx-click="delete" data-confirm="" />|,
           [{"delete", :sometimes}]},
          {"nothing taken away",
           ~S|<button phx-click="undeleted"><%= gettext("Save") %></button>|, []}
        ] do
      source = """
      defmodule Sample do
        def render(assigns) do
          ~H'''
          #{markup}
          '''
        end

        defp question(:cash), do: gettext("Delete the account?") <> hint()
        defp question(kind), do: gettext("Delete %{kind}?", kind: kind)
        defp hint, do: ""
        defp maybe(:cash), do: gettext("Delete the account?")
        defp maybe(_kind), do: nil
      end
      """

      read = for {control, _line, question} <- controls(source), do: {control, question}
      assert read == expected, what
    end
  end

  # Each control of the source's templates that takes something away: what says
  # so, its line, and whether it asks (`:asked`, `:none`, or `:sometimes`).
  defp controls(source) do
    for {function, tags} <- TemplateTree.templates(source),
        {_id, tag} <- Enum.sort(tags),
        said = said(tag, tags),
        do: {said, tag.line, question(tag.attrs["data-confirm"], function, source)}
  end

  defp said(tag, tags) do
    events = for name <- ~w(phx-click phx-submit), value = tag.attrs[name], do: value
    event = Enum.join(events ++ List.wrap(tag.attrs["phx-value-action"]), " ")

    cond do
      events != [] and taking?(event) ->
        event

      tag.attrs["phx-click"] || tag.tag == "button" ->
        tag |> labels(tags) |> Enum.find(&taking?/1)

      true ->
        nil
    end
  end

  # The first word of each text a control shows or is named by.
  defp labels(tag, tags) do
    texts =
      for each <- [tag | TemplateTree.descendants(tag, tags)],
          {:text, text} <- each.children,
          do: text

    ~r/gettext\(\s*"([A-Za-z]+)/
    |> Regex.scan(Enum.join([tag.attrs["aria-label"] | texts]), capture: :all_but_first)
    |> List.flatten()
  end

  defp taking?(text) do
    ~r/[a-z]+/i
    |> Regex.scan(text)
    |> Enum.any?(fn [word] -> String.downcase(word) in @taking end)
  end

  defp question(nil, _function, _source), do: :none

  defp question("{" <> expression, name, source) do
    tree = source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)
    function = tree |> LibSource.defs() |> List.keyfind(name, 0)

    values =
      expression
      |> String.slice(0..-2//1)
      |> Code.string_to_quoted!()
      |> SourceValues.of(function, tree)

    if Enum.all?(values, fn {value, _function} -> sentence?(value) end),
      do: :asked,
      else: :sometimes
  end

  defp question(text, _function, _source), do: if(sentence?(text), do: :asked, else: :sometimes)

  defp sentence?({:<>, _, [start, _rest]}), do: sentence?(start)
  defp sentence?({:gettext, _, [text | _]}), do: sentence?(text)
  defp sentence?(text), do: is_binary(text) and text != ""
end
