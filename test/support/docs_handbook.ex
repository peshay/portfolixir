defmodule Portfolixir.DocsHandbook do
  @moduledoc """
  Reads the app handbook for the docs tests as the set of its pages
  (Sprint 36 S1).

  The handbook was one file per language, `docs/product-documentation.md`
  and `docs/de/product-documentation.md`. Sprint 36 cuts it into a page per
  screen under `docs/handbook/` and `docs/de/handbook/`, and the docs tests
  keep reading what the handbook says, wherever a sentence now stands:
  `read!/2` answers every page of the language, front matter and all,
  joined in the order of their `order:` front matter, which is the order of
  the sections in the single file they came from. Before the cut, and for
  every other path, it reads the file itself.
  """

  @handbooks %{
    "docs/product-documentation.md" => "docs/handbook",
    "docs/de/product-documentation.md" => "docs/de/handbook"
  }

  @doc """
  The text of `path` under `root`; for a handbook's file, the text of all
  its pages once they exist.
  """
  @spec read!(Path.t(), Path.t()) :: String.t()
  def read!(path, root \\ ".") do
    with {:ok, dir} <- Map.fetch(@handbooks, path),
         [_ | _] = pages <- Path.wildcard(Path.join([root, dir, "*.md"])) do
      pages
      |> Enum.map(fn page -> {order!(page), File.read!(page)} end)
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map_join("\n\n", &elem(&1, 1))
    else
      _single_file -> File.read!(Path.join(root, path))
    end
  end

  @doc "`read!/1` with every run of white space folded to one space, line breaks included."
  @spec text!(Path.t()) :: String.t()
  def text!(path), do: path |> read!() |> String.replace(~r/\s+/, " ")

  @doc """
  What `text!/1` holds of `path` between the first `from` and the next `to`,
  usually two headings. Raises when either is missing.
  """
  @spec section!(Path.t(), String.t(), String.t()) :: String.t()
  def section!(path, from, to) do
    with [_before, rest] <- path |> text!() |> String.split(from, parts: 2),
         [body, _after] <- String.split(rest, to, parts: 2) do
      body
    else
      _missing -> raise ArgumentError, "#{path} has no section from #{from} to #{to}"
    end
  end

  defp order!(page) do
    with [_, front_matter] <- Regex.run(~r/\A---\r?\n(.*?)\r?\n---\r?\n/s, File.read!(page)),
         [_, order] <- Regex.run(~r/^order:[ \t]+(\d+)[ \t]*$/m, front_matter) do
      String.to_integer(order)
    else
      _ -> raise ArgumentError, "#{page}: a handbook page needs an `order:` in its front matter"
    end
  end
end
