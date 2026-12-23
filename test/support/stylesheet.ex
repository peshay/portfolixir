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
  def rules(text) do
    css = Regex.replace(~r{/\*.*?\*/}s, text, "")

    for [selector, body] <- Regex.scan(~r/([^{}]+)\{([^{}]*)\}/, css, capture: :all_but_first),
        do: {selector |> String.split() |> Enum.join(" "), body}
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
        do: {selector, String.trim(property), value |> String.split() |> Enum.join(" ")}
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
