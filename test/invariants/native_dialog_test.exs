defmodule Portfolixir.Invariants.NativeDialogTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]
  import PortfolixirWeb.TemplateTree, only: [ancestors: 2, classes: 1]

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # User story:
  # As a keyboard and screen-reader user opening any modal,
  # I want modals to be native <dialog> elements opened with showModal(),
  # so that focus containment, background inertness and Esc handling are
  # real instead of asserted (UX-DR9, issue 646 — aria-modal on a plain div
  # confines the screen reader's virtual cursor while Tab keeps walking the
  # page behind it).
  #
  # Acceptance criteria:
  # - No `aria-modal` attribute ships in the web layer: a native dialog
  #   opened modally is implicitly modal, and a non-dialog must not claim
  #   modality.
  # - Nothing but a `<dialog>` has a dialog's role or a modal's classes; a
  #   popover that leaves the page in reach is registered with its reason.
  # - Every `<dialog` carries the ModalDialog hook, so it actually opens
  #   with showModal() instead of staying hidden. That it stays open over a
  #   server patch, which strips the attribute the client set, is walked in
  #   `test/browser/securities_polish_test.exs`.

  @web_glob "lib/portfolixir_web/**/*.ex"

  test "no aria-modal attributes remain in the web layer" do
    offenders =
      @web_glob
      |> Path.wildcard()
      |> Enum.flat_map(fn path ->
        path
        |> File.read!()
        |> String.split("\n")
        |> Enum.with_index(1)
        |> Enum.filter(fn {line, _} -> String.contains?(line, "aria-modal") end)
        |> Enum.map(fn {_, lineno} -> "#{path}:#{lineno}" end)
      end)

    assert offenders == [], """
    aria-modal without native containment is worse than omitting it — use a
    native <dialog> with the ModalDialog hook (UX-DR9):
    #{Enum.join(offenders, "\n")}
    """
  end

  @popovers %{
    "lib/portfolixir_web/components/column_picker.ex" =>
      "the column choice beside its button: the page stays in reach, Escape closes it",
    "lib/portfolixir_web/live/securities/filter_popover.ex" =>
      "the filter builder under the list's bar: the page stays in reach"
  }

  test "only a <dialog> is drawn as one" do
    drawn =
      for path <- Path.wildcard(@web_glob),
          _tag <- hand_made(LibSource.read!(path)),
          do: path

    assert_registry(drawn, @popovers, "dialogs that are no <dialog>")
    assert drawn -- Map.keys(@popovers) == [], "a reason excuses one element"
  end

  test "a hand-made dialog is known by its role or by a modal's class" do
    for {markup, found} <- [
          {~s(<div class="modal-backdrop"><div class="modal" role="dialog"><form></form></div></div>),
           2},
          {~s(<section role="dialog" aria-label="Sheet"></section>), 1},
          {~s(<div role="alertdialog"></div>), 1},
          {~s(<div role={if @wide, do: "dialog"}></div>), 1},
          {~s(<aside class={["modal", @wide && "modal--wide"]}></aside>), 1},
          {~s(<.panel role="dialog" />), 1},
          {~s(<dialog class="modal" role="dialog"><header class="modal-head"></header></dialog>),
           0},
          {~s(<div class="popover" role="menu"></div>), 0}
        ] do
      source = "def view(assigns) do\n  ~H\"\"\"\n  #{markup}\n  \"\"\"\nend\n"
      assert length(hand_made(source)) == found, markup
    end
  end

  test "every <dialog> is opened by the ModalDialog hook" do
    for path <- Path.wildcard(@web_glob) do
      content = File.read!(path)
      dialogs = length(Regex.scan(~r/<dialog\b/, content))
      hooks = length(Regex.scan(~r/phx-hook="ModalDialog"/, content))

      assert dialogs == hooks, """
      #{path} renders #{dialogs} <dialog> element(s) but #{hooks} ModalDialog
      hook(s). A <dialog> without the hook never opens (no showModal() call).
      """
    end
  end

  # The dialogs whose form holds the footer beside the body: a rule of their
  # own pads it, and a walk measures the buttons' distance from the edge.
  @padded_by_its_own_rule %{
    "lib/portfolixir_web/live/dashboard/period_menu.ex" =>
      "`.period-dialog form > .modal-footer`, measured in test/browser/dashboard_period_menu.js",
    "lib/portfolixir_web/live/new_dashboard_live.ex" =>
      "`.new-dashboard-dialog form > .modal-footer`, measured in test/browser/new_dashboard_gallery.js"
  }

  # User story (issue 1138; the closing acts of Sprints 15 and 32):
  # As the operator pressing a dialog's last button,
  # I want every dialog's footer in the body's padding, in its own as the
  # dialog's child, or a band,
  # so that no button and no focus ring touches the dialog's edge.
  test "a dialog's footer stands where a padding reaches it" do
    flush =
      for path <- Path.wildcard(@web_glob),
          _footer <- flush_footers(LibSource.read!(path)),
          do: path

    assert_registry(flush, @padded_by_its_own_rule, "dialog footers no padding reaches")
    assert flush -- Map.keys(@padded_by_its_own_rule) == [], "a reason excuses one footer"
  end

  test "the check follows a footer to its dialog, through the function that draws it" do
    footer = ~s(<div class="modal-footer"><button>Save</button></div>)
    step = "def step(assigns) do\n  ~H\"\"\"\n  <form>#{footer}</form>\n  \"\"\"\nend\n"

    for {where, inside, drawn, flush} <- [
          {"the dialog's child", ~s(<div class="modal-body"></div>#{footer}), "", 0},
          {"in the body", ~s[<form><div class="modal-body"><p>#{footer}</p></div></form>], "", 0},
          {"in the form", ~s[<form><div class="modal-body"></div>#{footer}</form>], "", 1},
          {"a band", String.replace("<form>#{footer}</form>", "er\"", "er modal-footer--band\""),
           "", 0},
          {"a step in the body", ~s[<div class="modal-body"><%= step(assigns) %></div>], step, 0},
          {"a component in the body", ~s[<div class="modal-body"><.step /></div>], step, 0},
          {"a step beside the body", ~s[<div class="modal-body"></div><%= step(assigns) %>], step,
           1},
          {"a component beside the body", ~s[<div class="modal-body"></div><.step />], step, 1},
          {"in no dialog", "<p></p>", step, 1}
        ] do
      dialog =
        "def dialog(assigns) do\n  ~H\"\"\"\n  <dialog class=\"modal\">#{inside}</dialog>\n  \"\"\"\nend\n"

      assert length(flush_footers(dialog <> drawn)) == flush, where
    end
  end

  # The tags of a source that are drawn as a dialog without being one.
  defp hand_made(source) do
    for {_function, tags} <- TemplateTree.templates(source),
        {_id, %{tag: name} = tag} when name != "dialog" <- tags,
        to_string(tag.attrs["role"]) =~ ~r/\b(?:alert)?dialog\b/ or
          Enum.any?(classes(tag), &(&1 in ~w(modal modal-backdrop))),
        do: tag
  end

  # The footers of a source no padding reaches.
  defp flush_footers(source) do
    templates = TemplateTree.templates(source)

    for {function, tags} <- templates,
        {_id, footer} <- tags,
        "modal-footer" in classes(footer) and "modal-footer--band" not in classes(footer),
        around <- around(ancestors(footer, tags), function, templates),
        not padded?(around),
        do: footer
  end

  # What stands around a tag up to its dialog, once for each place its
  # function is drawn at.
  defp around(tags_around, function, templates) do
    places = if Enum.any?(tags_around, &dialog?/1), do: [], else: drawn_at(function, templates)
    others = Enum.reject(templates, &(elem(&1, 0) == function))

    if places == [] do
      [tags_around]
    else
      for {caller, outside} <- places,
          outer <- around(outside, caller, others),
          do: tags_around ++ outer
    end
  end

  defp drawn_at(function, templates) do
    for {caller, tags} <- templates,
        {_id, tag} <- tags,
        draws?(tag, function),
        do: {caller, [tag | ancestors(tag, tags)]}
  end

  defp draws?(tag, function) do
    tag.tag == ".#{function}" or
      Enum.any?(tag.children, fn
        {:text, text} -> text =~ ~r/\b#{function}\(/
        {:node, _id} -> false
      end)
  end

  defp padded?([nearest | _] = around),
    do: dialog?(nearest) or Enum.any?(around, &("modal-body" in classes(&1)))

  defp padded?([]), do: false

  defp dialog?(tag), do: "modal" in classes(tag)
end
