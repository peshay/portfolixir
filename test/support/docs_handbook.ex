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

  The repository's own pages are read and folded once a run and stand in
  `:persistent_term`, which hands a text out without copying it: many cases
  ask for the same pages, and folding the API reference takes a tenth of a
  second. A VM that runs tests again after an edit of a page
  would read the old text.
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
  def read!(path, root \\ ".")
  def read!(path, "."), do: once({:raw, path}, fn -> read_from(path, ".") end)
  def read!(path, root), do: read_from(path, root)

  @doc """
  `read!/1` on one line: every run of white space is one space, and neither
  the `>` before each line of a quoted note nor the `\\` that continues a
  command on its next line is left in the sentence.
  """
  @spec text!(Path.t()) :: String.t()
  def text!(path), do: once({:folded, path}, fn -> path |> read!() |> fold() end)

  @doc """
  The section `heading` opens, on one line as `text!/1` folds it, up to the
  next heading of its level or above. `heading` is the whole line, its `#`s
  included. Raises when the page has no such line.
  """
  @spec section!(Path.t(), String.t()) :: String.t()
  def section!(path, heading) do
    with :error <- section(path, heading),
         do: raise(ArgumentError, "#{path} has no heading #{heading}")
  end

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

  @doc """
  Reads a table of statements against the pages and raises with one line per
  sentence that does not hold, so a run names everything a rewritten page
  lost:

      DocsHandbook.states!([
        {"docs/features.md", says: ["no advice"], gone: ["trading bot"]},
        {"docs/features.md", under: "### Non-goals today", says: ["No payment"]}
      ])

  A row names a page and the sentences it `says` and those that are `gone`
  from it, each a string or a regex met by the page's text on one line; with
  `under`, by the section of that heading (`section!/2`). A label quoted from
  the catalogue may hold a no-break space (`Ab 5 %`) where the page has a
  plain one: a string's are read as plain ones, as the page's own are.
  """
  @spec states!([{Path.t(), keyword()}]) :: :ok
  def states!(rows) do
    case Enum.flat_map(rows, fn {path, row} -> gaps(path, row) end) do
      [] -> :ok
      gaps -> raise ExUnit.AssertionError, message: Enum.join(gaps, "\n")
    end
  end

  defp gaps(path, row) do
    row = Keyword.validate!(row, [:under, says: [], gone: []])

    case row[:under] && section(path, row[:under]) do
      nil -> gaps(text!(path), path, row)
      :error -> ["#{path} has no heading #{row[:under]}"]
      section -> gaps(section, "#{path}, #{row[:under]},", row)
    end
  end

  defp gaps(text, place, row) do
    unsaid =
      for sentence <- row[:says], not (text =~ plain(sentence)), do: {"does not say", sentence}

    kept = for sentence <- row[:gone], text =~ plain(sentence), do: {"still says", sentence}

    for {verb, sentence} <- unsaid ++ kept,
        do: "#{place} #{verb}: #{if is_binary(sentence), do: sentence, else: inspect(sentence)}"
  end

  defp section(path, heading) do
    [marks, _title] = String.split(heading, " ", parts: 2)
    # A single # may be a comment in a block of commands, so it ends nothing.
    next = Regex.compile!("^\#{2,#{byte_size(marks)}} ", "m")

    case String.split("\n" <> read!(path), "\n#{heading}\n", parts: 2) do
      [_before, rest] -> rest |> String.split(next, parts: 2) |> hd() |> fold()
      _missing -> :error
    end
  end

  defp plain(sentence) when is_binary(sentence), do: String.replace(sentence, "\u00A0", " ")
  defp plain(regex), do: regex

  defp fold(text) do
    text
    |> plain()
    |> String.replace(~r/^> ?/m, "")
    |> String.replace(~r/\\$/m, "")
    |> String.replace(~r/\s+/, " ")
  end

  # Two cases that ask at once both read, and store the same text.
  defp once(key, read) do
    with nil <- :persistent_term.get({__MODULE__, key}, nil) do
      text = read.()
      :persistent_term.put({__MODULE__, key}, text)
      text
    end
  end

  defp read_from(path, root) do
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

  defp order!(page) do
    with [_, front_matter] <- Regex.run(~r/\A---\r?\n(.*?)\r?\n---\r?\n/s, File.read!(page)),
         [_, order] <- Regex.run(~r/^order:[ \t]+(\d+)[ \t]*$/m, front_matter) do
      String.to_integer(order)
    else
      _ -> raise ArgumentError, "#{page}: a handbook page needs an `order:` in its front matter"
    end
  end
end
