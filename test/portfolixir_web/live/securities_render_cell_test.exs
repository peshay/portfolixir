defmodule PortfolixirWeb.SecuritiesRenderCellTest do
  # The cells of the securities list, in the table and in the phone row:
  # what each column prints, the state its colour stands for, and that no
  # stored value becomes markup (#1365: no cell is built by `raw/1`). The
  # locale's separators are format_test.exs. Every name and figure is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.PageHelpers

  import PortfolixirWeb.SecuritiesPage,
    only: [row_cells: 2, show_columns: 2]

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Clock

  @source Path.expand("../../../lib/portfolixir_web/live/securities_live.ex", __DIR__)

  # What a figure's colour says, by the class its cell carries.
  @states %{
    "decimal-positive" => :gain,
    "decimal-negative" => :loss,
    "decimal-neutral" => :flat,
    "is-flat" => :flat
  }

  defp day(offset), do: Date.add(Clock.today(), offset)

  # A figure as read: its text, with its state where it is coloured.
  defp figure(node) do
    classes = node |> Floki.find("span") |> Floki.attribute("class")

    case Enum.filter(classes, &Map.has_key?(@states, &1)) do
      [] -> text(node)
      [class] -> {text(node), @states[class]}
    end
  end

  # User story (#1365, #1201, #1525):
  # As the operator reading the securities list,
  # I want a gain, a loss, a flat day and a missing figure told apart in
  # every change column, in the table and on the phone,
  # so that a colour or a sign never says something else than the figure.
  #
  # Acceptance criteria, a row each:
  # - The day's change reads signed with two places, the percents with one
  #   and "%" glued on; what rounds to nothing is unsigned and flat.
  # - A day's change without a second close is empty, one from a stale close
  #   a dash; so is a 1M or 1Y return without a figure.
  # - The phone row's change is the table's; without one it is a dash.
  test "the change columns and the phone row say gain, loss, flat or nothing", %{conn: conn} do
    rows = [
      {"Rise AG", [{-400, "50"}, {-40, "80"}, {-1, "100.00"}, {0, "102.50"}],
       [{"+2.50", :gain}, {"+2.5%", :gain}, {"+28.1%", :gain}, {"+105.0%", :gain}],
       {"+2.5%", :gain}},
      {"Fall AG", [{-1, "100"}, {0, "97.25"}], [{"-2.75", :loss}, {"-2.8%", :loss}, "—", "—"],
       {"-2.8%", :loss}},
      {"Flat AG", [{-1, "100"}, {0, "100.004"}], [{"0.00", :flat}, {"0.0%", :flat}, "—", "—"],
       {"0.0%", :flat}},
      {"Unpriced AG", [], ["", "", "—", "—"], "—"},
      {"Stale AG", [{-20, "100"}, {-19, "101"}], ["—", "—", "—", "—"], nil}
    ]

    stored =
      for {name, closes, cells, phone} <- rows do
        security = create_security!(name: name)
        put_quotes!(security, for({offset, close} <- closes, do: {day(offset), close}))
        {security, cells, phone}
      end

    view = open(conn, "/securities")
    show_columns(view, ~w(name day_change_abs day_change_pct performance_1m performance_1y))
    page = document(view)

    for {security, cells, phone} <- stored do
      [_menu, _name | read] = Floki.find(page, "#security-row-#{security.id} > td")
      assert Enum.map(read, &figure/1) == cells, security.name

      change = node!(page, "#security-phone-#{security.id} .phone-row__figure2")
      if phone, do: assert(figure(change) == phone, security.name)
    end
  end

  # User story (R-148, #700, #799):
  # As the operator reading the securities list,
  # I want the class I stated told from one the page derived, and a control
  # where I have stated none,
  # so that I do not take a guess for a fact and can state it at once.
  #
  # Acceptance criteria, in the table and in the phone row:
  # - A stated class is a badge and no control.
  # - A derived one is a badge that says "Derived" to a screen reader, with
  #   the control beside it; neither is the control alone.
  # - The control offers every class after an empty choice, names itself, and
  #   is one of its own in each of the two rows.
  test "the class cell tells stated, derived and none apart", %{conn: conn} do
    stated = create_security!(name: "Stated AG", isin: "XS0000900158", asset_class: "equity")

    # No class stored and none in the name; a logo beside an ISIN tells
    # "equity" (Security.effective_asset_class/1).
    derived =
      overwrite!(create_security!(name: "Nordwind Beteiligungen", isin: "XS0000900166"),
        asset_class: nil,
        attributes: %{"logo_path" => "/logos/synthetic.png"}
      )

    assert Security.effective_asset_class(derived) == "equity"
    none = create_security!(name: "Rohdaten Posten", asset_class: nil)

    view = open(conn, "/securities")
    show_columns(view, ~w(name asset_class))
    page = document(view)

    for {row, form} <- [
          {"#security-row-", "quick-assign-"},
          {"#security-phone-", "phone-quick-assign-"}
        ],
        {security, badge, form?} <- [
          {stated, [{"stated", "Equity"}], false},
          {derived, [{"derived", "Derived: ≈Equity"}], true},
          {none, [], true}
        ] do
      cell = Floki.find(page, "#{row}#{security.id}")
      label = "#{security.name} #{row}"

      assert for(
               node <- Floki.find(cell, "[data-asset-class]"),
               do: {hd(Floki.attribute(node, "data-asset-class")), text(node, sep: "")}
             ) == badge,
             label

      forms = Floki.find(cell, "form[phx-change='quick_assign_asset_class']")
      ids = if form?, do: ["#{form}#{security.id}"], else: []
      assert Floki.attribute(forms, "id") == ids, label

      for node <- forms do
        assert attribute(node, "select", "aria-label") == "Assign asset class"

        assert for(
                 option <- Floki.find(node, "option"),
                 do: {text(option), attribute(option, "option", "value")}
               ) == [{"—", ""} | AssetClasses.options()],
               label
      end
    end

    assert text(page, "#security-row-#{derived.id} .visually-hidden") == "Derived:"
  end

  # User story (#1365, the "render_cell raw/1" line):
  # As the operator whose securities an import, a provider or an agent named,
  # I want every stored text a column can show read as text,
  # so that no note and no name becomes a part of the page.
  #
  # Acceptance criteria:
  # - Every column of the registry that shows a stored text is in the table
  #   at once, its value written as markup: the cell reads the value's own
  #   characters and holds no element of it. The phone row does as well.
  # - A column added to the registry is in the test with it.
  test "a stored text reads as text in every column", %{conn: conn} do
    security = create_security!(name: "Synthetic Cell Markup", ticker: "SCM")

    stored =
      for %{source: source} = field <- SecurityFields.fields(), source != :metric do
        {field, ~s(<b class="stored">#{String.replace("#{field.key}", "_", " ")} & "co"</b>)}
      end

    texts = for {%{type: type}, _markup} = entry when type != :boolean <- stored, do: entry
    assert length(texts) >= 14

    {columns, attributes} = Enum.split_with(texts, fn {field, _} -> field.source == :column end)

    overwrite!(
      security,
      for({field, markup} <- columns, do: {field.key, markup}) ++
        [attributes: Map.new(attributes, fn {%{source: {_, key}}, markup} -> {key, markup} end)]
    )

    view = open(conn, "/securities")
    show_columns(view, for({field, _markup} <- texts, do: to_string(field.key)))
    row = node!(view, "#security-row-#{security.id}")

    for {field, markup} <- texts do
      assert row |> text(sep: "") |> String.downcase() =~ String.downcase(markup),
             "#{field.key} does not read as stored"
    end

    assert Floki.find(document(view), "b.stored") == []
    assert text(view, "#security-phone-#{security.id}", sep: "") =~ ~s(<b class="stored">)
  end

  # User story (E25 S3, F29, #888):
  # As the operator browsing my securities with the provider's columns shown,
  # I want a stored attribute of an unexpected shape shown as an empty cell,
  # so that one odd value never takes the whole page down.
  #
  # Acceptance criteria:
  # - A number and its text read as text; a map and a list as an empty cell,
  #   and so does a column without a value.
  # - A provider is a badge's text, a feed goes by its name; without one the
  #   cell holds no empty badge or box.
  test "a stored attribute of any shape leaves the list standing", %{conn: conn} do
    odd =
      overwrite!(create_security!(name: "Odd Attributes AG", ticker: nil),
        provider: "coingecko",
        feed: "COINGECKO",
        latest_feed: "MANUAL",
        attributes: %{
          "exchange_name" => %{"nested" => "value"},
          "market_url" => ["a", "list"],
          "market_cap_rank" => "12"
        }
      )

    bare =
      overwrite!(create_security!(name: "Bare AG", ticker: nil),
        provider: nil,
        feed: nil,
        latest_feed: nil
      )

    view = open(conn, "/securities")

    show_columns(
      view,
      ~w(name provider feed latest_feed ticker_symbol attr_exchange_name attr_market_url
         attr_market_cap_rank)
    )

    assert row_cells(view, odd) == ["coingecko", "CoinGecko", "Manual", "", "", "", "12"]
    assert row_cells(view, bare) == List.duplicate("", 7)

    for {security, marked} <- [{odd, ["coingecko", "CoinGecko", "Manual"]}, {bare, []}] do
      row = node!(view, "#security-row-#{security.id}")
      assert texts(row, "td .badge, td code") == marked, security.name
    end
  end

  # Every function clause of `source` as `{name, line, lines}`: the lines on
  # which it states markup itself, past the templates' escaping -- a call of
  # a function named `raw` (`raw/1` as imported, `Phoenix.HTML.raw/1` under
  # whatever name the module goes by, piped into or captured) or the
  # `{:safe, markup}` pair such a call answers.
  defp function_raw_calls(source) do
    {:ok, ast} = Code.string_to_quoted(source, columns: true)

    {_ast, clauses} =
      Macro.prewalk(ast, [], fn
        {kind, meta, [head | _body]} = node, acc when kind in [:def, :defp] ->
          {node, [{function_name(head), meta[:line], raw_calls(node)} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(clauses)
  end

  defp function_name({:when, _meta, [head | _guards]}), do: function_name(head)
  defp function_name({name, _meta, _args}) when is_atom(name), do: name

  defp raw_calls({_kind, clause_meta, _parts} = clause) do
    {_ast, lines} =
      Macro.prewalk(clause, [], fn
        # `Phoenix.HTML.raw(x)` and `HTML.raw(x)`: a call, with its
        # parentheses. `since.raw`, a field read, has none and is no call.
        {{:., _dot, [_module, :raw]}, meta, args} = node, acc when is_list(args) ->
          if meta[:no_parens], do: {node, acc}, else: {node, [meta[:line] | acc]}

        # `raw(x)` as imported, and `x |> raw()`.
        {:raw, meta, args} = node, acc when is_list(args) ->
          {node, [meta[:line] | acc]}

        # `&raw/1` and `&Phoenix.HTML.raw/1`.
        {:&, meta, [{:/, _slash, [{:raw, _name, context}, _arity]}]} = node, acc
        when is_atom(context) ->
          {node, [meta[:line] | acc]}

        {:&, meta, [{:/, _slash, [{{:., _dot, [_module, :raw]}, _call, _args}, _arity]}]} = node,
        acc ->
          {node, [meta[:line] | acc]}

        # `{:safe, markup}`, what `raw/1` answers. A pair has no line of its
        # own in the tree: the clause's stands for it.
        {:safe, _markup} = node, acc ->
          {node, [clause_meta[:line] | acc]}

        node, acc ->
          {node, acc}
      end)

    lines |> Enum.reverse() |> Enum.uniq()
  end

  # User story (#1365, the "render_cell raw/1" line; R-148):
  # As the owner who does not read the code,
  # I want no securities cell built by `raw/1`,
  # so that the escaping of a stored value cannot be forgotten in a string
  # and the Sobelow gate holds without a skip.
  #
  # Acceptance criteria:
  # - No function of `securities_live.ex` calls `raw/1` or
  #   `Phoenix.HTML.raw/1`: not a `render_cell/2` clause, and not a helper a
  #   clause hands its cell to, as the asset-class cell's is.
  # - The file carries no `sobelow_skip` annotation for `XSS.Raw`.
  # - None builds the `{:safe, markup}` pair that call answers.
  # - The scan finds the clauses and the asset-class cell's helper (it is
  #   not vacuous), and it flags every spelling of the call and the pair in a
  #   module written to break the rule, in a clause and in a helper.
  test "no function of the Securities page builds markup with raw/1" do
    source = File.read!(@source)
    functions = function_raw_calls(source)

    assert Enum.count(functions, &match?({:render_cell, _line, _calls}, &1)) >= 10
    assert Enum.any?(functions, &match?({:asset_class_cell, _line, _calls}, &1))

    assert Enum.filter(functions, fn {_name, _line, calls} -> calls != [] end) == []

    refute source =~ ~r/sobelow_skip\s*\[[^\]]*XSS\.Raw/,
           "a function of the Securities page is exempt from Sobelow's XSS.Raw"

    attack = """
    defmodule Attack do
      alias Phoenix.HTML

      defp render_cell(%{render_hint: :badge}, value) do
        Phoenix.HTML.raw("<span>" <> value <> "</span>")
      end

      defp render_cell(field, value) when is_map(field), do: raw(value)

      defp render_cell(_field, value) do
        assigns = %{value: value}
        ~H"<code>{@value}</code>"
      end

      defp other(value), do: raw(value)

      defp renamed(value), do: HTML.raw(value)

      defp piped(value) do
        value
        |> to_string()
        |> raw()
      end

      defp captured(values), do: Enum.map(values, &raw/1)

      def captured_remote(values), do: Enum.map(values, &Phoenix.HTML.raw/1)

      defp raw_material(raw), do: raw <> "a variable of that name is no call"

      defp render_cell(%{render_hint: :text}, value), do: {:safe, "<span>" <> value <> "</span>"}

      defp paired(values), do: Enum.map(values, &{:safe, ["<b>", &1, "</b>"]})
    end
    """

    assert function_raw_calls(attack) == [
             {:render_cell, 4, [5]},
             {:render_cell, 8, [8]},
             {:render_cell, 10, []},
             {:other, 15, [15]},
             {:renamed, 17, [17]},
             {:piped, 19, [22]},
             {:captured, 25, [25]},
             {:captured_remote, 27, [27]},
             {:raw_material, 29, []},
             {:render_cell, 31, [31]},
             {:paired, 33, [33]}
           ]
  end
end
