defmodule Portfolixir.Stylesheet do
  @moduledoc "Reads `priv/static/app.css`: its rules, and the design tokens of each theme."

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
  def css, do: File.read!(@path)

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
  @spec rules(String.t()) :: [{String.t(), String.t()}]
  def rules(text \\ css()) do
    css = Regex.replace(~r{/\*.*?\*/}s, text, "")

    for [selector, body] <- Regex.scan(~r/([^{}]+)\{([^{}]*)\}/, css, capture: :all_but_first),
        do: {selector |> String.split() |> Enum.join(" "), body}
  end

  @doc "The tokens `theme`'s own block sets, each `--name`'s value by its name without the dashes."
  @spec tokens(theme()) :: %{String.t() => String.t()}
  def tokens(theme) do
    case Regex.run(Map.fetch!(@themes, theme), css(), capture: :all_but_first) do
      [body] ->
        ~r/--([\w-]+)\s*:\s*([^;]+);/
        |> Regex.scan(body, capture: :all_but_first)
        |> Map.new(fn [name, value] -> {name, String.trim(value)} end)

      nil ->
        flunk("no token block for #{theme}")
    end
  end

  @doc """
  The value the token `name` has in `theme`: the block's own or, where it sets
  none, `:root`'s, with a `var(--other)` followed to its value.
  """
  @spec token!(theme(), String.t()) :: String.t()
  def token!(theme, name) do
    set = Map.merge(tokens(:root), tokens(theme))
    follow(set, name)
  end

  defp follow(set, name) do
    case Map.fetch(set, name) do
      {:ok, "var(--" <> rest} -> follow(set, String.trim_trailing(rest, ")"))
      {:ok, value} -> value
      :error -> flunk("no token --#{name}")
    end
  end
end
