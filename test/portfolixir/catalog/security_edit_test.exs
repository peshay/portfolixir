defmodule Portfolixir.Catalog.SecurityEditTest do
  use ExUnit.Case, async: true

  import Portfolixir.DataCase, only: [errors_on: 1]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Input.Text

  # A security as it was read from the database.
  defp stored(fields), do: Security |> struct!(fields) |> Ecto.put_meta(state: :loaded)

  # User story (E25 S5, G23):
  # As the operator whose imports find a security by its ISIN, WKN or ticker,
  # I want an identifier I change checked against the catalog's rule for it,
  # so that a lookalike never takes the place of the one my exports carry.
  #
  # Acceptance criteria:
  # - A changed ISIN, WKN or ticker that breaks its rule is an error at its
  #   field, naming the rule; one that keeps it is taken.
  # - An identifier resent as it is stored is no change and is not checked, nor
  #   is one a new security comes with.
  test "a changed identifier meets the catalog's rule for it" do
    kept = %{isin: "DE000ACME000", wkn: "ACM-8", ticker_symbol: "ÄCME"}
    security = stored(Map.merge(kept, %{name: "Example AG", currency_code: "EUR"}))

    isin = "is not an ISIN (two letters, nine letters or digits and a check digit)"
    wkn = "is not a WKN (six letters or digits)"
    ticker = "must be printable ASCII characters"

    for {field, value, errors} <- [
          {:isin, "DE000ACME008", %{}},
          # Another check digit, a Cyrillic letter that reads as an E, one
          # character more or less, no country, a letter as the check digit.
          {:isin, "DE000ACME009", %{isin: [isin]}},
          {:isin, "D\u0415000ACME008", %{isin: [isin]}},
          {:isin, "DE000ACME0006", %{isin: [isin]}},
          {:isin, "DE000ACME06", %{isin: [isin]}},
          {:isin, "1E000ACME002", %{isin: [isin]}},
          {:isin, "DE000ACME00E", %{isin: [isin]}},
          {:wkn, "ACM008", %{}},
          {:wkn, "ACM08", %{wkn: [wkn]}},
          {:wkn, "ACM0080", %{wkn: [wkn]}},
          {:wkn, "ACM\u04150", %{wkn: [wkn]}},
          {:ticker_symbol, "ACME", %{}},
          {:ticker_symbol, "\u0410CME", %{ticker_symbol: [ticker]}}
        ] do
      changed = Security.changeset(security, %{field => value})
      assert {value, errors_on(changed)} == {value, errors}
    end

    assert Security.changeset(security, Map.put(kept, :name, "Renamed AG")).valid?

    assert %Security{}
           |> Security.changeset(%{name: "New AG", currency_code: "EUR", isin: "DE000ACME009"})
           |> Map.fetch!(:valid?)
  end

  # User story (E25 S6, G02):
  # As the operator whose journal copies a security whole on every change,
  # I want its attributes bounded as they are stored, the kept ones included,
  # so that no writer that adds a key a call grows them without end.
  test "the attributes are bounded once merged with the stored ones" do
    half = String.duplicate("x", div(Text.attributes_max_bytes(), 2))
    security = stored(name: "Example AG", currency_code: "EUR", attributes: %{"first" => half})
    second = &Security.changeset(security, %{attributes: %{"second" => &1}})

    assert errors_on(second.(half)) == %{
             attributes: ["must be at most #{Text.attributes_max_bytes()} bytes as JSON"]
           }

    # What the map's own syntax leaves room for beside the first half.
    fits = String.slice(half, 0..-30//1)
    assert second.(fits).changes.attributes == %{"first" => half, "second" => fits}
  end
end
