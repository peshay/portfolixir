defmodule Portfolixir.Invariants.RowMenuKeyboardTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  @app_shell "lib/portfolixir_web/components/app_shell.ex"

  # A tag, a keyword list or a script that makes a menu (a selector finds one); a
  # button that says it opens one ("true" says "menu"); and a kebab by its
  # picture, its class or the name it had before it was named for its row.
  @menu ~r/(?<![\w-])(?<!\[(?=role=))role["']?\s*(?:=>?|:|,)\s*(?:\{[^}]*)?["']menu["']/
  @trigger ~r/aria-haspopup["']?\s*(?:=>?|:|,)\s*(?:\{[^}]*)?["'](?:menu|true)["']/
  @kebab ~r/ellipsis_vertical|⋮|&vellip;|row-actions__kebab|Open actions menu/

  # `{file, function} => reason`.
  @menus %{
    {@app_shell, :row_menu} => "the one shell of a row's actions, on every list",
    {"lib/portfolixir_web/live/securities/row_context_menu.ex", :menu} =>
      "the securities list's items in the same markup, which it brought in"
  }

  @triggers %{
    {@app_shell, :row_kebab} => "the one kebab, named for its row",
    {"lib/portfolixir_web/live/dashboard/period_menu.ex", :bar} =>
      "the page's one period button, no row's; its name says the period"
  }

  @kebabs %{
    {@app_shell, :row_kebab} => "the one kebab, named for its row",
    {@app_shell, :icon_paths} => "the drawing of the picture itself"
  }

  # What binds a menu to the one keyboard behaviour: the hook that moves the
  # focus, and Escape, which closes the menu wherever the focus is.
  @bindings [
    {"phx-hook", "PositionedMenu"},
    {"phx-window-keydown", "close_row_menu"},
    {"phx-key", "Escape"}
  ]

  # User story (#858, board 05 of the 2026-09-23 pass):
  # As the operator working a list by keyboard,
  # I want every row menu to answer the same keys,
  # so that what I learn on one list works on the next.
  #
  # Acceptance criteria (WAI-ARIA menu pattern, DESIGN.md → Do's and Don'ts):
  # - A menu is drawn in two places, whatever its tag, and each mounts the one
  #   hook, closes on Escape and names its kebab. What the keys do, and where
  #   the focus goes, is measured on /securities by
  #   test/browser/securities_polish_test.exs.
  test "every row menu is the shared one: its hook, its Escape and its kebab's name" do
    assert_registry(places(@menu), @menus, "places that draw a menu")

    assert for({path, source} <- sources(@menu), lack <- lacking(source), do: {path, lack}) == []
  end

  # User story (#870; WCAG 2.4.6, 4.1.2):
  # As an operator using a screen reader,
  # I want every row's kebab named for its row,
  # so that a list of buttons is not the same name dozens of times — and the
  # surfaces cannot drift apart again, because there is only one kebab.
  #
  # Acceptance criteria:
  # - No other module of the web layer draws a kebab, by its picture, its class
  #   or the generic "Open actions menu", nor a button that opens a menu. The
  #   names of the one there is are read on the pages by
  #   test/portfolixir_web/live/row_kebab_names_test.exs.
  test "every row kebab is the shared trigger" do
    assert_registry(places(@trigger), @triggers, "buttons that open a menu")
    assert_registry(places(@kebab), @kebabs, "places that draw a kebab")
  end

  test "a menu or a kebab of another make is found, whatever draws it" do
    for {what, pattern, body} <- [
          {"another tag", @menu, template(~s|<ul role="menu"></ul>|)},
          {"after an expression", @menu, template(~s|<div :if={@n > 0} role="menu"></div>|)},
          {"a computed role", @menu, template(~s|<div role={if @open, do: "menu"}></div>|)},
          {"attributes handed on", @menu, ~s|panel(%{rest: [role: "menu"]})|},
          {"a script", @menu, template(~s|<script>el.setAttribute('role', 'menu')</script>|)},
          {"its own button", @trigger, template(~s|<button aria-haspopup="menu">⋮</button>|)},
          {"a menu, said by true", @trigger, template(~s|<a aria-haspopup="true">More</a>|)},
          {"the picture", @kebab, template(~s|<AppShell.icon name={:ellipsis_vertical} />|)},
          {"the picture, handed on", @kebab, ~s|button(icon: :ellipsis_vertical)|},
          {"the character", @kebab, template(~s|<button aria-label="Actions">⋮</button>|)}
        ] do
      source = "defmodule A do\n  def a, do: 1\n\n  def drawn(assigns), do: #{body}\nend\n"
      assert functions(source, pattern) == [:drawn], what
    end

    none =
      template("""
      <%!-- role="menu", an ellipsis_vertical --%>
      <button data-role="menu" role="menuitem" aria-haspopup="dialog">…</button>
      <script>
        // the row menu (role="menu") and its kebab ⋮
        control.closest("[role='menu']");
      </script>
      """)

    for pattern <- [@menu, @trigger, @kebab] do
      source = "defmodule A do\n  # role: \"menu\", ⋮\n  def drawn(assigns), do: #{none}\nend\n"
      assert functions(source, pattern) == []
    end
  end

  test "each binding a menu lacks is named, and so is a menu no template draws" do
    shared =
      ~s|:if={@n > 0} role="menu" phx-hook="PositionedMenu" phx-key="Escape" | <>
        ~s|phx-window-keydown="close_row_menu" data-trigger={@trigger}|

    for {menu, expected} <- [
          {"<div #{shared}></div>", []},
          {"<ul #{shared}></ul>", []},
          {"<div #{String.replace(shared, "phx-hook", "id")}></div>", ["phx-hook"]},
          {"<div #{String.replace(shared, "Escape", "Tab")}></div>", ["phx-key"]},
          {"<div #{String.replace(shared, "phx-window-keydown", "phx-click")}></div>",
           ["phx-window-keydown"]},
          {"<div #{String.replace(shared, "data-trigger", "id")}></div>", ["data-trigger"]},
          {"<script>el.setAttribute('role', 'menu')</script>", ["a menu no tag draws"]}
        ] do
      source = "defmodule A do\n  def drawn(assigns), do: #{template(menu)}\nend\n"
      assert lacking(source) == expected, menu
    end
  end

  defp template(markup), do: ~s|~H"""\n#{markup}\n"""|

  # The sources of the web layer the pattern may stand in, comments and all.
  defp sources(pattern) do
    for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
        source = LibSource.read!(path),
        source =~ pattern,
        do: {path, source}
  end

  defp places(pattern) do
    for {path, source} <- sources(pattern),
        function <- functions(source, pattern),
        do: {path, function}
  end

  # The functions of a source that hold the pattern, in code or in a template,
  # comments left out.
  defp functions(source, pattern) do
    text = without_comments(source)

    starts =
      for {name, head, _} <- LibSource.defs(LibSource.parse!(source)), do: {line(head), name}

    for [{at, _length} | _] <- Regex.scan(pattern, text, return: :index), uniq: true do
      line = text |> binary_part(0, at) |> String.split("\n") |> length()

      starts
      |> Enum.filter(&(elem(&1, 0) <= line))
      |> Enum.max(fn -> {0, :module} end)
      |> elem(1)
    end
  end

  defp line({:when, _meta, [head | _guards]}), do: line(head)
  defp line({_name, meta, _args}), do: meta[:line]

  # Each comment becomes its line breaks, so that the lines keep their numbers.
  defp without_comments(source) do
    Regex.replace(~r/<%!--.*?--%>|^\s*(?:#|\/\/)[^\n]*/ms, source, fn comment ->
      String.replace(comment, ~r/[^\n]/, "")
    end)
  end

  # What the menus of a source lack of the shared behaviour.
  defp lacking(source) do
    menus =
      for {_function, tags} <- TemplateTree.templates(source),
          {_id, tag} <- Enum.sort(tags),
          tag.raw =~ @menu,
          do: tag

    drawn = @menu |> Regex.scan(without_comments(source)) |> length()

    for(tag <- menus, {name, value} <- @bindings, tag.attrs[name] != value, do: name) ++
      for(tag <- menus, tag.attrs["data-trigger"] in [nil, true, ""], do: "data-trigger") ++
      if(length(menus) < drawn, do: ["a menu no tag draws"], else: [])
  end
end
