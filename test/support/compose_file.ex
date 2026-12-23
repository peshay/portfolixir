defmodule Portfolixir.ComposeFile do
  @moduledoc """
  The repository's Compose files read as Compose reads them: parsed, with a
  service's environment filled in from the variables the operator sets.
  """

  @paths ["docker-compose.yml", "docker-compose.dev.yml"]

  @typedoc "A variable's value from the operator's shell or `.env`; nil when it is not set."
  @type lookup :: %{optional(String.t()) => String.t()} | (String.t() -> String.t() | nil)

  @doc "The repository's Compose files: the deployment's and the development stack's."
  @spec paths() :: [String.t()]
  def paths, do: @paths

  @doc "The parsed file at `path`."
  @spec read!(String.t()) :: map()
  def read!(path), do: path |> File.read!() |> parse!()

  @doc "A Compose file's text, parsed; a merged anchor (`<<: *name`) is filled in."
  @spec parse!(String.t()) :: map()
  def parse!(yaml), do: YamlElixir.read_from_string!(yaml, merge_anchors: true)

  @doc """
  The variables `service` gets, by name, with the operator's variables in
  `set`: each its value, nil where Compose hands on a variable that is not
  set, or `{:required, message}` where Compose refuses to start.
  """
  @spec environment(map(), lookup()) :: %{
          String.t() => String.t() | nil | {:required, String.t()}
        }
  def environment(service, set \\ %{}), do: variables(service["environment"], set)

  @doc "`environment/2` for any part of a file that names variables: a map or a `NAME=value` list."
  @spec variables(map() | [String.t()] | nil, lookup()) :: %{
          String.t() => String.t() | nil | {:required, String.t()}
        }
  def variables(named, set) do
    set = if is_map(set), do: &Map.get(set, &1), else: set

    for {name, value} <- pairs(named), into: %{} do
      {name, if(is_nil(value), do: set.(name), else: fill_in(to_string(value), set))}
    end
  end

  @doc """
  The variables a `.env` file's text sets, each with its value as Compose reads
  the line: without its quotes, and without a comment after it. The last line
  of a name counts.
  """
  @spec dotenv(String.t()) :: %{String.t() => String.t()}
  def dotenv(text) do
    line = ~r/^[ \t]*(?:export[ \t]+)?([A-Za-z_]\w*)[ \t]*[=:][ \t]*(.*)$/m

    for [name, value] <- Regex.scan(line, text, capture: :all_but_first),
        into: %{},
        do: {name, dotenv_value(value)}
  end

  defp dotenv_value(value) do
    case Regex.run(~r/\A(?:'([^']*)'|"([^"]*)")/, value, capture: :all_but_first) do
      nil -> value |> String.replace(~r/(\A|\s)#.*\z/, "") |> String.trim()
      quoted -> List.last(quoted)
    end
  end

  @doc "Whether a variable's name says that it holds a key, a token, a password or another secret."
  @spec secret_name?(String.t()) :: boolean()
  def secret_name?(name) do
    name =~ ~r/(^|_)(KEYS?|TOKENS?|SALT|COOKIE)(_|$)|PASSWORD|PASSPHRASE|SECRET|CREDENTIAL/
  end

  defp pairs(nil), do: []
  defp pairs(named) when is_map(named), do: named

  defp pairs(named) when is_list(named) do
    for entry <- named do
      case String.split(entry, "=", parts: 2) do
        [name, value] -> {name, value}
        [name] -> {name, nil}
      end
    end
  end

  defp fill_in(text, set) do
    interpolate(text, set, "")
  catch
    {:required, message} -> {:required, message}
  end

  defp interpolate("", _set, done), do: done
  defp interpolate("$$" <> rest, set, done), do: interpolate(rest, set, done <> "$")

  defp interpolate("${" <> rest, set, done) do
    {inner, rest} = braced(rest, 1, "")
    interpolate(rest, set, done <> reference(inner, set))
  end

  defp interpolate("$" <> rest, set, done) do
    [name] = Regex.run(~r/\A[A-Za-z_]\w*/, rest)
    interpolate(String.replace_prefix(rest, name, ""), set, done <> (set.(name) || ""))
  end

  defp interpolate(<<char::utf8, rest::binary>>, set, done),
    do: interpolate(rest, set, done <> <<char::utf8>>)

  # The text up to the brace that closes the reference, and what follows it.
  defp braced("}" <> rest, 1, inner), do: {inner, rest}
  defp braced("}" <> rest, depth, inner), do: braced(rest, depth - 1, inner <> "}")
  defp braced("${" <> rest, depth, inner), do: braced(rest, depth + 1, inner <> "${")

  defp braced(<<char::utf8, rest::binary>>, depth, inner),
    do: braced(rest, depth, inner <> <<char::utf8>>)

  # `NAME`, `NAME-default`, `NAME?message` or `NAME+other`; a colon before the
  # sign counts an empty value as not set.
  @reference ~r/\A(?<name>\w+)(?:(?<colon>:?)(?<sign>[-?+])(?<word>.*))?\z/s

  defp reference(inner, set) do
    %{"name" => name, "colon" => colon, "sign" => sign, "word" => word} =
      Regex.named_captures(@reference, inner)

    value = set.(name)
    set? = if colon == ":", do: value not in [nil, ""], else: value != nil

    case {sign, set?} do
      {"+", true} -> interpolate(word, set, "")
      {"+", false} -> ""
      {_sign, true} -> value
      {"-", false} -> interpolate(word, set, "")
      {"?", false} -> throw({:required, word})
      {"", false} -> value || ""
    end
  end
end
