defmodule Portfolixir.Stylesheet do
  @moduledoc """
  Reads `priv/static/app.css`: its rules, and the design tokens of each theme.
  The file is read and taken apart once a run and held in `:persistent_term`.
  """

  import ExUnit.Assertions, only: [flunk: 1]

  @path "priv/static/app.css"

  @themes %{
    root: ~r/\A:root \{(.*?)\n\}/s,
    system_dark: ~r/@media \(prefers-color-scheme: dark\) \{\s*:root \{(.*?)\n  \}/s,
    light: ~r/\n\[data-theme="light"\] \{(.*?)\n\}/s,
    dark: ~r/\n\[data-theme="dark"\] \{(.*?)\n\}/s
  }

  @typedoc "The block that sets a theme's tokens; `:root` is the light default."
  @type theme :: :root | :system_dark | :light | :dark

  @doc "The stylesheet's text."
  @spec css() :: String.t()
  def css, do: held(:css, fn -> File.read!(@path) end)

  @doc """
  The declarations of the top-level rule written for exactly `selector`; fails
  the test when there is none. Of several, the first.
  """
  @spec block!(String.t()) :: String.t()
  def block!(selector) do
    case Regex.run(~r/(?:^|\n)#{Regex.escape(selector)} \{([^}]*)\}/, css()) do
      [_, body] -> body
      nil -> flunk("no top-level rule for #{selector}")
    end
  end

  @doc """
  Every rule as `{selector, declarations}` in the order of the file, comments
  removed; a rule inside an at-rule (`@media`) stands beside the others.
  Reads the stylesheet, or a gate's attack text.
  """
  @spec rules() :: [{String.t(), String.t()}]
  def rules, do: held(:rules, fn -> rules(css()) end)

  @spec rules(String.t()) :: [{String.t(), String.t()}]
  def rules(text), do: for({_around, selector, body} <- placed_rules(text), do: {selector, body})

  @doc """
  Every rule as `{around, selector, declarations}`, like `rules/1`: `around`
  are the at-rules it stands in, the outermost first, such as
  `["@media (max-width: 560px)"]`, and none for a rule of the top level.
  """
  @spec placed_rules(String.t()) :: [{[String.t()], String.t(), String.t()}]
  def placed_rules(text \\ css()) do
    {rules, []} =
      ~r/([^{}]*)([{}])/
      |> Regex.scan(Regex.replace(~r{/\*.*?\*/}s, text, ""), capture: :all_but_first)
      |> Enum.reduce({[], []}, fn
        [head, "{"], {rules, open} ->
          {rules, [head |> String.split(";") |> List.last() |> squish() | open]}

        [body, "}"], {rules, [selector | around]} ->
          # What closes without declarations of its own is an at-rule's block.
          if String.trim(body) == "",
            do: {rules, around},
            else: {[{Enum.reverse(around), selector, body} | rules], around}
      end)

    Enum.reverse(rules)
  end

  @doc """
  Every declaration of every rule as `{selector, property, value}`, in the
  order of `rules/1`.
  """
  @spec declarations() :: [{String.t(), String.t(), String.t()}]
  def declarations, do: held(:declarations, fn -> declarations(css()) end)

  @spec declarations(String.t()) :: [{String.t(), String.t(), String.t()}]
  def declarations(text) do
    for {selector, body} <- rules(text),
        declaration <- String.split(body, ";"),
        [property, value] <- [String.split(declaration, ":", parts: 2)],
        do: {selector, String.trim(property), squish(value)}
  end

  @functions ~r/#[0-9a-f]{3,8}\b|\b(?:rgba?|hsla?|hwb|lab|lch|oklab|oklch|color)\(/i
  @names ~r/(?<![\w-])(?:#{Enum.join(~w(
    aliceblue antiquewhite aqua aquamarine azure beige bisque black blanchedalmond blue blueviolet
    brown burlywood cadetblue chartreuse chocolate coral cornflowerblue cornsilk crimson cyan
    darkblue darkcyan darkgoldenrod darkgr[ae]y darkgreen darkkhaki darkmagenta darkolivegreen
    darkorange darkorchid darkred darksalmon darkseagreen darkslateblue darkslategr[ae]y
    darkturquoise darkviolet deeppink deepskyblue dimgr[ae]y dodgerblue firebrick floralwhite
    forestgreen fuchsia gainsboro ghostwhite gold goldenrod gr[ae]y green greenyellow honeydew
    hotpink indianred indigo ivory khaki lavender lavenderblush lawngreen lemonchiffon lightblue
    lightcoral lightcyan lightgoldenrodyellow lightgr[ae]y lightgreen lightpink lightsalmon
    lightseagreen lightskyblue lightslategr[ae]y lightsteelblue lightyellow lime limegreen linen
    magenta maroon mediumaquamarine mediumblue mediumorchid mediumpurple mediumseagreen
    mediumslateblue mediumspringgreen mediumturquoise mediumvioletred midnightblue mintcream
    mistyrose moccasin navajowhite navy oldlace olive olivedrab orange orangered orchid
    palegoldenrod palegreen paleturquoise palevioletred papayawhip peachpuff peru pink plum
    powderblue purple rebeccapurple red rosybrown royalblue saddlebrown salmon sandybrown seagreen
    seashell sienna silver skyblue slateblue slategr[ae]y snow springgreen steelblue tan teal
    thistle tomato turquoise violet wheat white whitesmoke yellow yellowgreen
  ),
         "|")})(?![\w(-])/i

  @doc """
  The colours `value` writes out: in hex, by a colour function or by name. A
  `var(--...)`, `transparent`, `currentColor` and a system colour are none.
  """
  @spec literal_colours(String.t()) :: [String.t()]
  def literal_colours(value) do
    value = Regex.replace(~r/"[^"]*"|'[^']*'/, value, "")
    for pattern <- [@functions, @names], [found] <- Regex.scan(pattern, value), do: found
  end

  @doc "The tokens `theme`'s own block sets, each `--name`'s value by its name without the dashes."
  @spec tokens(theme()) :: %{String.t() => String.t()}
  def tokens(theme) do
    held({:tokens, theme}, fn ->
      case Regex.run(Map.fetch!(@themes, theme), css(), capture: :all_but_first) do
        [body] -> set_in(body)
        nil -> flunk("no token block for #{theme}")
      end
    end)
  end

  @doc "The accents the operator can choose, each a `[data-accent]` block."
  @spec accents() :: [String.t()]
  def accents do
    for {selector, _body} <- rules(),
        [_, accent] <- [Regex.run(~r/\A\[data-accent="(\w+)"\]\z/, selector)],
        do: accent
  end

  @doc """
  The value the token `name` has in `theme`, under `accent` when one is given:
  the accent's or the theme's own or, where they set none, `:root`'s, with a
  `var(--other)` followed to its value.
  """
  @spec token!(theme(), String.t(), String.t() | nil) :: String.t()
  def token!(theme, name, accent \\ nil) do
    chosen = if accent, do: set_in(block!(~s([data-accent="#{accent}"]))), else: %{}

    tokens(:root) |> Map.merge(tokens(theme)) |> Map.merge(chosen) |> follow(name)
  end

  defp held(key, read) do
    case :persistent_term.get({__MODULE__, key}, nil) do
      nil -> tap(read.(), &:persistent_term.put({__MODULE__, key}, &1))
      held -> held
    end
  end

  defp squish(text), do: text |> String.split() |> Enum.join(" ")

  defp set_in(body) do
    ~r/--([\w-]+)\s*:\s*([^;]+);/
    |> Regex.scan(body, capture: :all_but_first)
    |> Map.new(fn [name, value] -> {name, String.trim(value)} end)
  end

  defp follow(set, name) do
    case Map.fetch(set, name) do
      {:ok, "var(--" <> rest} -> follow(set, String.trim_trailing(rest, ")"))
      {:ok, value} -> value
      :error -> flunk("no token --#{name}")
    end
  end
end
