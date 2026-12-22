defmodule Portfolixir.Input.Blank do
  @moduledoc """
  A blank sent for a field whose schema has a default.

  `Ecto.Changeset.cast/4` puts the schema's default in the place of an empty
  string or one of spaces, on a correction as on a create: an amount sent as
  `""` was stored as `0` over the recorded figure, and nothing said so. A
  field a record cannot be without is refused for a blank as for a null, so
  the changeset runs `as_null/2` over it after its cast and the required
  check answers.
  """

  import Ecto.Changeset

  @doc """
  Whether `field` was sent as a blank, a value `cast/4` replaces: an empty
  string, or one of spaces after the trim cast itself applies
  (`Ecto.Type.trim/2`). A field left out or sent as `nil` was not. Read from
  the cast's params, which hold atom- and string-keyed attributes alike under
  string keys.
  """
  @spec sent?(Ecto.Changeset.t(), atom()) :: boolean()
  def sent?(%Ecto.Changeset{params: params, types: types} = changeset, field) do
    case Map.fetch(params || %{}, Atom.to_string(field)) do
      {:ok, value} -> Ecto.Type.trim(types[field], value) in changeset.empty_values
      :error -> false
    end
  end

  @doc "Reads each of `fields` that was sent as a blank as the null it stands for."
  @spec as_null(Ecto.Changeset.t(), [atom()]) :: Ecto.Changeset.t()
  def as_null(changeset, fields) do
    Enum.reduce(fields, changeset, fn field, changeset ->
      if sent?(changeset, field), do: put_change(changeset, field, nil), else: changeset
    end)
  end
end
