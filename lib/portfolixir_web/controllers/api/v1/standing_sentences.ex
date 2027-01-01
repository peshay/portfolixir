defmodule PortfolixirWeb.Api.V1.StandingSentences do
  @moduledoc """
  The form of `standing_sentences.txt`, which names the sentences that
  `PortfolixirWeb.Api.V1.BasisParam` leaves out of a short answer: one line for
  each, its route without `/api/v1`, its key path in the answer and its digest.
  Lines with a `#` are the file's head.
  """

  @typedoc "A route, a key path in its answer, the digest of the sentence there."
  @type sentence :: {String.t(), String.t(), String.t()}

  @doc "The sentences a text in the file's form names."
  @spec parse(String.t()) :: [sentence()]
  def parse(text) do
    for line <- String.split(text, "\n", trim: true), not String.starts_with?(line, "#") do
      [route, path, digest] = String.split(line, " ")
      {route, path, digest}
    end
  end

  @doc "The text that names `sentences`, one line each, under the head `text` has."
  @spec write([sentence()], String.t()) :: String.t()
  def write(sentences, text) do
    head = text |> String.split("\n") |> Enum.take_while(&String.starts_with?(&1, "#"))
    lines = for {route, path, digest} <- Enum.sort(sentences), do: "#{route} #{path} #{digest}"
    Enum.join(head ++ lines, "\n") <> "\n"
  end

  @doc "A sentence's digest: what the file holds in its place."
  @spec digest(String.t()) :: String.t()
  def digest(sentence),
    do: :sha256 |> :crypto.hash(sentence) |> Base.encode16(case: :lower) |> binary_part(0, 16)
end
