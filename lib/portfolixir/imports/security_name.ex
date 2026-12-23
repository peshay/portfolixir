defmodule Portfolixir.Imports.SecurityName do
  @moduledoc """
  A security's name as a Portfolio Performance JSON export writes it, and the
  joined form the import may have stored for it.

  Portfolio Performance sometimes writes a name with a space between every
  character ("V e n t i s c a S . A ."). `read/1` joins such a name, so the
  asset-class heuristics find its legal form (ADR-0012), and keeps every
  other name as written.

  Up to Sprint 42 the import also joined a name when more than half of its
  words were one character long, which turned "V + S AG" into "V+SAG" and hid
  its legal form. `joined/1` is that reading: securities and content hashes
  stored under it are still found by it (`Portfolixir.Imports.ImportHash`,
  `Portfolixir.Imports.SecurityResolver`), and so is a letter-spaced name a
  CSV import stored as written. A name it leaves alone has one form. The
  other way, from the joined name back to a content hash over the written
  one, a JSON row keeps the name as the file writes it
  (`Portfolixir.Imports.Entry`, `written_name`).
  """

  # Fewer words than this are initials ("A G"), never a letter-spaced name.
  @min_words 4

  @doc "The name the JSON import keeps for `name` as the file writes it."
  @spec read(String.t() | nil) :: String.t() | nil
  def read(nil), do: nil

  def read(name) when is_binary(name) do
    if Enum.all?(words(name), &one_character?/1), do: joined(name), else: name
  end

  @doc """
  `name` without its spaces when it has at least four words and more than
  half of them are one character long, else `name` itself.
  """
  @spec joined(String.t() | nil) :: String.t() | nil
  def joined(nil), do: nil

  def joined(name) when is_binary(name) do
    words = words(name)

    if length(words) >= @min_words and Enum.count(words, &one_character?/1) * 2 > length(words),
      do: Enum.join(words),
      else: name
  end

  # Byte for byte the split every stored joined name was made with.
  defp words(name), do: String.split(name, ~r/\s+/, trim: true)

  defp one_character?(word), do: String.length(word) == 1
end
