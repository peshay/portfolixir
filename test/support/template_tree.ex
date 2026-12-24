defmodule PortfolixirWeb.TemplateTree do
  @moduledoc """
  The `~H` templates of a source as trees of tags, for a gate that must know
  what stands inside what: a control under its label, a dialog's buttons in the
  body that pads them.

  `templates/1` answers each template with the function it stands in. A
  template is a map of nodes by id: `%{id, tag, attrs, raw, line, parent,
  children}`, the root 0, a child `{:node, id}` or `{:text, text}`; a tag's
  attributes are read past quotes and `{...}` expressions, each value as it is
  written, and an expression's output (`<%= ... %>`) counts as text.
  `compiled/1` answers a template as code instead, for a gate that asks what an
  expression does wherever it stands.

  Markup built as a string is not read, and a component's own template is
  another tree.
  """

  alias Phoenix.LiveView.HTMLEngine
  alias Phoenix.LiveView.TagEngine
  alias Portfolixir.LibSource

  @typedoc "A tag of a template."
  @type tag :: %{
          id: non_neg_integer(),
          tag: String.t() | :root,
          attrs: %{String.t() => String.t() | true},
          raw: String.t(),
          line: pos_integer(),
          parent: non_neg_integer() | nil,
          children: [{:node, pos_integer()} | {:text, String.t()}]
        }

  @type template :: %{non_neg_integer() => tag()}

  @void ~w(area base br col embed hr img input link meta source track wbr)

  @doc """
  The templates of `source`, each with the name of its function; read once a
  run and held in `:persistent_term`, as several gates ask for every source's.
  """
  @spec templates(String.t()) :: [{atom(), template()}]
  def templates(source) do
    key = {__MODULE__, :erlang.md5(source)}
    :persistent_term.get(key, nil) || tap(read(source), &:persistent_term.put(key, &1))
  end

  defp read(source) do
    for {function, _head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
        {:sigil_H, meta, [{:<<>>, _, [text]}, _modifiers]} <- LibSource.nodes(body) do
      heredoc? = meta[:delimiter] == ~s(""")
      {function, parse(text, if(heredoc?, do: meta[:line] + 1, else: meta[:line]))}
    end
  end

  @doc """
  A `~H` node as the code it compiles to, each expression at the line it is
  written on, and any other node as it is; for `Macro.prewalk/2`.
  """
  @spec compiled(Macro.t()) :: Macro.t()
  def compiled({:sigil_H, meta, [{:<<>>, _, [text]}, _modifiers]}) do
    heredoc? = meta[:delimiter] == ~s(""")

    TagEngine.compile(text,
      line: if(heredoc?, do: meta[:line] + 1, else: meta[:line]),
      caller: Code.env_for_eval([]),
      tag_handler: HTMLEngine
    )
  end

  def compiled(node), do: node

  @doc "The tags around `tag`, the nearest first."
  @spec ancestors(tag(), template()) :: [tag()]
  def ancestors(%{parent: parent}, _tags) when parent in [nil, 0], do: []
  def ancestors(%{parent: parent}, tags), do: [tags[parent] | ancestors(tags[parent], tags)]

  @doc "The tags inside `tag`, in the order of the template."
  @spec descendants(tag(), template()) :: [tag()]
  def descendants(tag, tags) do
    Enum.flat_map(tag.children, fn
      {:node, id} -> [tags[id] | descendants(tags[id], tags)]
      _text -> []
    end)
  end

  @doc "The words of a tag's `class`, those of an expression included."
  @spec classes(tag()) :: [String.t()]
  def classes(tag) do
    case tag.attrs["class"] do
      nil -> []
      value -> ~r/[\w-]+/ |> Regex.scan(value) |> List.flatten()
    end
  end

  defp parse(body, first_line) do
    root = %{id: 0, tag: :root, attrs: %{}, raw: "", line: first_line, parent: nil, children: []}

    {nodes, _stack} =
      body
      |> tokens(first_line)
      |> Enum.reduce({%{0 => root}, [0]}, fn token, {nodes, [top | _] = stack} ->
        case token do
          {:text, text} ->
            {update_in(nodes[top].children, &(&1 ++ [{:text, text}])), stack}

          {:close, tag} ->
            {nodes, close(stack, nodes, tag)}

          {:open, tag, raw, line, self_closing} ->
            id = map_size(nodes)

            node = %{
              id: id,
              tag: tag,
              attrs: attrs(raw),
              raw: raw,
              line: line,
              parent: top,
              children: []
            }

            nodes =
              nodes |> Map.put(id, node) |> update_in([top, :children], &(&1 ++ [{:node, id}]))

            if self_closing or tag in @void, do: {nodes, stack}, else: {nodes, [id | stack]}
        end
      end)

    nodes
  end

  defp close(stack, nodes, tag) do
    case Enum.find_index(stack, &(&1 != 0 and nodes[&1].tag == tag)) do
      nil -> stack
      index -> Enum.drop(stack, index + 1)
    end
  end

  defp tokens(body, line), do: tokens(body, line, [])

  defp tokens("", _line, acc), do: Enum.reverse(acc)

  defp tokens("<%!--" <> rest, line, acc), do: skip_to(rest, "--%>", line, acc)
  defp tokens("<!--" <> rest, line, acc), do: skip_to(rest, "-->", line, acc)

  defp tokens("<%" <> rest, line, acc) do
    [code, rest] = String.split(rest, "%>", parts: 2)
    line = line + count_lines(code)
    # An expression's output counts as text; a block's `do`/`end` does not.
    output? = String.starts_with?(code, "=") and not Regex.match?(~r/\b(do|->)\s*$/, code)
    tokens(rest, line, if(output?, do: [{:text, "<%#{code}%>"} | acc], else: acc))
  end

  defp tokens("</" <> rest, line, acc) do
    [tag, rest] = String.split(rest, ">", parts: 2)
    tokens(rest, line + count_lines(tag), [{:close, String.trim(tag)} | acc])
  end

  defp tokens("<" <> rest, line, acc) do
    case Regex.run(~r/^[A-Za-z.:][\w.:-]*/, rest) do
      [tag] ->
        {raw, rest} =
          tag_body(binary_part(rest, byte_size(tag), byte_size(rest) - byte_size(tag)), "")

        self_closing = String.ends_with?(raw, "/")
        token = {:open, tag, "<" <> tag <> raw <> ">", line, self_closing}
        tokens(rest, line + count_lines(raw), [token | acc])

      nil ->
        tokens(rest, line, [{:text, "<"} | acc])
    end
  end

  defp tokens(body, line, acc) do
    [text | _] = String.split(body, "<", parts: 2)
    rest = binary_part(body, byte_size(text), byte_size(body) - byte_size(text))
    tokens(rest, line + count_lines(text), [{:text, text} | acc])
  end

  defp skip_to(rest, marker, line, acc) do
    [skipped, rest] = String.split(rest, marker, parts: 2)
    tokens(rest, line + count_lines(skipped), acc)
  end

  # A tag's attributes up to its `>`, past quotes and `{...}` expressions
  # (which may hold a `>`).
  defp tag_body(">" <> rest, raw), do: {raw, rest}
  defp tag_body("", raw), do: {raw, ""}

  defp tag_body("\"" <> rest, raw) do
    [quoted, rest] = String.split(rest, "\"", parts: 2)
    tag_body(rest, raw <> "\"" <> quoted <> "\"")
  end

  defp tag_body("{" <> rest, raw) do
    {expression, rest} = braces(rest, 1, "{")
    tag_body(rest, raw <> expression)
  end

  defp tag_body(<<char::utf8, rest::binary>>, raw), do: tag_body(rest, raw <> <<char::utf8>>)

  defp braces(rest, 0, acc), do: {acc, rest}
  defp braces("", _depth, acc), do: {acc, ""}
  defp braces("{" <> rest, depth, acc), do: braces(rest, depth + 1, acc <> "{")
  defp braces("}" <> rest, depth, acc), do: braces(rest, depth - 1, acc <> "}")

  defp braces("\"" <> rest, depth, acc) do
    {string, rest} = string_body(rest, "")
    braces(rest, depth, acc <> "\"" <> string <> "\"")
  end

  defp braces(<<char::utf8, rest::binary>>, depth, acc),
    do: braces(rest, depth, acc <> <<char::utf8>>)

  # An Elixir string inside an expression, past escapes; `#{...}` inside it
  # holds no quote this reader needs to see.
  defp string_body("\\" <> <<char::utf8, rest::binary>>, acc),
    do: string_body(rest, acc <> "\\" <> <<char::utf8>>)

  defp string_body("\"" <> rest, acc), do: {acc, rest}
  defp string_body("", acc), do: {acc, ""}

  defp string_body(<<char::utf8, rest::binary>>, acc),
    do: string_body(rest, acc <> <<char::utf8>>)

  # name="value", name={expression} and a bare name, read left to right
  # past expressions; a value is compared as written.
  defp attrs(raw) do
    raw
    |> String.replace(~r/^<[^\s>\/]+/, "")
    |> read_attrs(%{})
  end

  defp read_attrs(rest, acc) do
    rest = String.trim_leading(rest)

    case Regex.run(~r/^([^\s=\/>{"]+)(=?)/, rest) do
      [whole, name, "="] ->
        value_and_rest = binary_part(rest, byte_size(whole), byte_size(rest) - byte_size(whole))
        {value, rest} = attr_value(value_and_rest)
        read_attrs(rest, Map.put(acc, name, value))

      [whole, name, ""] ->
        read_attrs(
          binary_part(rest, byte_size(whole), byte_size(rest) - byte_size(whole)),
          Map.put(acc, name, true)
        )

      nil ->
        case rest do
          "{" <> more -> more |> braces(1, "{") |> elem(1) |> read_attrs(acc)
          "" -> acc
          <<_::utf8, more::binary>> -> read_attrs(more, acc)
        end
    end
  end

  defp attr_value("\"" <> rest) do
    [value, rest] = String.split(rest, "\"", parts: 2)
    {value, rest}
  end

  defp attr_value("{" <> rest), do: braces(rest, 1, "{")
  defp attr_value(rest), do: {"", rest}

  defp count_lines(text), do: text |> String.graphemes() |> Enum.count(&(&1 == "\n"))
end
