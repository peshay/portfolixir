defmodule Portfolixir.Invariants.LibSourceTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # User story:
  # As the maintainer who trusts the source gates instead of reading every
  # diff,
  # I want the one parse of lib/ they share to hold every file, and to read
  # an attack source as it reads a file,
  # so that no gate is green because a file was missing from the parse, or
  # because its attack took another way than the code it polices.
  test "every file of lib/ is held with its text and one tree" do
    paths = Path.wildcard("lib/**/*.ex")
    assert paths != []

    missing =
      for path <- paths,
          text = File.read!(path),
          # The same term twice, not two equal ones: a tree that is not held
          # is parsed at every call.
          LibSource.read!(path) != text or
            not :erts_debug.same(LibSource.parse!(text), LibSource.parse!(text)),
          do: path

    assert missing == [], "files of lib/ the shared parse lacks:\n" <> Enum.join(missing, "\n")
  end

  test "a text that is no file of lib/ gets the tree a file with that text has" do
    text = LibSource.read!("lib/portfolixir/net/http.ex")
    # One more line end: the same code, another text, so nothing holds it.
    copy = text <> "\n"

    refute :erts_debug.same(LibSource.parse!(copy), LibSource.parse!(copy))
    assert LibSource.parse!(copy) == LibSource.parse!(text)
    assert LibSource.parse(copy) == {:ok, LibSource.parse!(text)}
    assert {:error, _reason} = LibSource.parse("<b :if={@row}>{@row}</b> <% end %>")

    assert LibSource.read!("mix.exs") == File.read!("mix.exs")
  end

  # A head's own name is no call; a recursion ends; a call into another module,
  # an operator and a variable of a function's name are none of the module's.
  test "a function reaches what it calls, pipes to or captures, through any number of steps" do
    tree =
      LibSource.parse!("""
      defmodule Sample do
        def a(list), do: list |> b() |> Enum.map(&c/1)
        defp b(list) when list != [], do: d(list)
        defp b(list), do: b([list])
        defp c(x), do: Other.d(x + 1)
        defp d(list), do: list
        def e(d), do: d
      end
      """)

    assert LibSource.reaches(tree)
           |> Map.new(fn {name, reached} -> {name, Enum.sort(reached)} end) ==
             %{a: [:a, :b, :c, :d], b: [:b, :d], c: [:c], d: [:d], e: [:e]}
  end
end
