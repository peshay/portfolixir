defmodule Portfolixir.Invariants.SourceAliasesTest do
  use ExUnit.Case, async: true

  alias Portfolixir.SourceAliases

  # User story (security review 2026-11, N-82):
  # As the maintainer who trusts the source gates instead of reading every
  # diff,
  # I want the reader they share to find a module however a file names it,
  # so that the way a file spells an alias cannot decide whether the web layer
  # stays off the Repo or a write path off the derived layer.
  #
  # Acceptance criteria:
  # - Every form of alias directive is resolved: one module, one module under
  #   another name (`as:`), several modules in braces, a `require` with `as:`,
  #   and an alias built on an earlier alias.
  # - A module counts as a call's target, as a captured function and as a value
  #   handed on; a comment and a string name none.

  # {the form, a module's body, every module the reader must find in it}
  @forms [
    {"the full name", ["def rows(q), do: Acme.Store.all(q)"], ["Acme.Store"]},
    {"the Elixir prefix", ["def rows(q), do: Elixir.Acme.Store.all(q)"], ["Acme.Store"]},
    {"a quoted atom", [~s|def rows(q), do: :"Elixir.Acme.Store".all(q)|], ["Acme.Store"]},
    {"a captured function", ["def reader, do: &Acme.Store.all/1"], ["Acme.Store"]},
    {"one alias", ["alias Acme.Store", "def rows(q), do: Store.all(q)"], ["Acme.Store"]},
    {"an alias under another name",
     ["alias Acme.Store, as: Shelf", "def rows(q), do: Shelf.all(q)"], ["Acme.Store"]},
    {"an alias handed on as a value",
     ["alias Acme.Store, as: Shelf", "def raw, do: Acme.Sql.run(Shelf)"],
     ["Acme.Store", "Acme.Sql"]},
    {"braces", ["alias Acme.{Store, Cart}", "def rows(q), do: {Cart, Store.all(q)}"],
     ["Acme.Store", "Acme.Cart"]},
    {"braces with options",
     ["alias Acme.{Cart, Store}, warn: false", "def rows(q), do: Store.all(q)"],
     ["Acme.Cart", "Acme.Store"]},
    {"a submodule in braces",
     ["alias Acme.{Store.Memo, Cart}", "def rows(q), do: {Cart, Memo.all(q)}"],
     ["Acme.Store.Memo", "Acme.Cart"]},
    {"a require under another name",
     ["require Acme.Store, as: Shelf", "def rows(q), do: Shelf.all(q)"], ["Acme.Store"]},
    {"an alias built on an alias",
     ["alias Acme, as: App", "alias App.Store, as: Shelf", "def rows(q), do: Shelf.all(q)"],
     ["Acme", "Acme.Store"]},
    {"a submodule through its parent's alias",
     ["alias Acme.Store, as: Shelf", "def rows(q), do: Shelf.Memo.all(q)"],
     ["Acme.Store", "Acme.Store.Memo"]},
    {"an alias inside a function",
     ["def rows(q) do", "  alias Acme.Store, as: Shelf", "  Shelf.all(q)", "end"],
     ["Acme.Store"]},
    {"one name for two modules",
     ["alias Acme.Store", "alias Acme.Old.Store", "def rows(q), do: Store.Memo.all(q)"],
     ["Acme.Store", "Acme.Old.Store", "Acme.Store.Memo", "Acme.Old.Store.Memo"]},
    {"another module under the name, a comment and a string",
     [
       "alias Acme.Cart, as: Store",
       "# Acme.Store.all/1",
       ~s|def rows, do: {Store, "Acme.Store"}|
     ], ["Acme.Cart"]}
  ]

  test "a module is found in every form a source can name it" do
    misread =
      for {form, body, expected} <- @forms,
          source = "defmodule Synthetic do\n  #{Enum.join(body, "\n  ")}\nend\n",
          # The first module a source names is its own.
          [[:Synthetic] | read] = SourceAliases.references(source),
          read = Enum.map(read, &Enum.join(&1, ".")),
          Enum.sort(read) != Enum.sort(expected),
          do: "#{form}: #{inspect(read)}"

    assert misread == [], Enum.join(misread, "\n")
  end
end
