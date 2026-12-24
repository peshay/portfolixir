defmodule Portfolixir.Catalog.QuoteTest do
  # What makes a quote storable but for its bounds, which are in
  # `provider_data_bounds_test.exs`.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Catalog.Quote

  # User story:
  # As a local portfolio maintainer,
  # I want stored quotes to carry Decimal closes and a known provenance source,
  # so that chart history is reproducible and auditable from local data.
  #
  # Acceptance criteria:
  # - A quote of a known source is accepted, its close a Decimal even where
  #   it came as text; one of any other source is refused.
  # - A quote without its security, day, close or source is refused on each.
  test "a quote names one of the known sources" do
    known = ~w(auto manual coingecko portfolio_performance)
    assert Quote.sources() == known

    for source <- known do
      quote = changeset(source)
      assert {source, errors_on(quote)} == {source, %{}}
      assert get_field(quote, :close) == Decimal.new("123.45")
    end

    for source <- ["rumour", "MANUAL", "trade"] do
      assert {source, errors_on(changeset(source))} == {source, %{source: ["is invalid"]}}
    end
  end

  test "a quote needs its security, day, close and source" do
    missing = ["can't be blank"]

    assert errors_on(Quote.changeset(%Quote{}, %{})) ==
             %{security_id: missing, date: missing, close: missing, source: missing}
  end

  defp changeset(source) do
    Quote.changeset(%Quote{}, %{
      security_id: 1,
      date: ~D[2026-05-15],
      close: "123.45",
      source: source
    })
  end
end
