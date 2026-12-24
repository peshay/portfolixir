defmodule Portfolixir.DataCaseTest do
  use Portfolixir.DataCase, async: true

  defmodule Shape do
    @moduledoc false
    use Ecto.Schema

    embedded_schema do
      field(:kind, Ecto.Enum, values: [:security, :cash_account])
      field(:name, :string)
    end
  end

  # User story (#916):
  # As a maintainer writing a schema test,
  # I want `errors_on/1` to render every changeset error as its message,
  # so that an `Ecto.Enum` field's error reads like any other field's and no
  # test has to match `changeset.errors` by hand.
  #
  # Acceptance criteria:
  # - An `Ecto.Enum` cast error, whose opts carry its parameterized type,
  #   renders as "is invalid".
  # - A placeholder the message names is still filled from the opts; one it
  #   does not name is never rendered, whatever its value.
  test "errors_on/1 renders each error as its message, its placeholders filled" do
    enum = cast(%Shape{}, %{kind: "portfolio"}, [:kind])
    assert {_message, opts} = enum.errors[:kind]
    assert match?({:parameterized, _}, opts[:type])

    for {name, changeset, errors} <- [
          {"an enum that does not cast", enum, %{kind: ["is invalid"]}},
          {"a placeholder", %Shape{} |> change(name: "ab") |> validate_length(:name, min: 3),
           %{name: ["should be at least 3 character(s)"]}},
          {"an option no message names, which has no string form",
           %Shape{}
           |> change()
           |> add_error(:kind, "is not %{wanted}",
             wanted: "a cash account",
             type: {:not, :stringable}
           ), %{kind: ["is not a cash account"]}}
        ] do
      assert errors_on(changeset) == errors, name
    end
  end

  # User story:
  # As the maintainer whose suite runs under load,
  # I want the reads a page starts side by side to wait for the test's one
  # connection,
  # so that a page whose first read is slow is not drawn as one that failed.
  #
  # Acceptance criteria:
  # - A read that finds the connection taken past the pool's own limit (a
  #   tenth of a second, looked at once a second) still gets its answer.
  test "a read waits for the test's one connection however long another holds it" do
    slow = Task.async(fn -> Repo.query!("SELECT pg_sleep(1.3)") end)
    Process.sleep(50)

    assert {:ok, %{rows: [[1]]}} = Repo.query("SELECT 1")
    Task.await(slow)
  end
end
