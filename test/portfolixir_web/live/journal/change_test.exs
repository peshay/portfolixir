defmodule PortfolixirWeb.Journal.ChangeTest do
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Portfolixir.Journal.Entry
  alias PortfolixirWeb.Journal.Change
  alias PortfolixirWeb.PrivacyMode

  test "a delete whose before-image was not stored folds no values" do
    assert Change.build(%Entry{operation: :delete}) == %{lines: [:deleted], values: []}
  end

  # User story:
  # As the operator reading a changed note in the journal,
  # I want the line to hold its start and the fold more of it,
  # so that one long text does not push every other entry off my screen.
  test "a long value is cut in its line, and later in the fold" do
    long = &String.duplicate("x", &1)
    update = &%Entry{operation: :update, before: %{"notes" => "a"}, after: %{"notes" => &1}}

    for {length, line, fold} <- [
          {80, long.(80), long.(80)},
          {81, long.(79) <> "…", long.(81)},
          {300, long.(79) <> "…", long.(300)},
          {301, long.(79) <> "…", long.(299) <> "…"}
        ] do
      change = Change.build(update.(long.(length)))
      assert change.lines == [{"notes", "a", line}], "a line of #{length} characters"
      assert change.values == [{"notes", "a", fold}], "a fold of #{length} characters"
    end
  end

  # User story (#1503):
  # As the operator reading an entry whose values are too large for the page,
  # I want the line to say that they are left out and how large they are,
  # so that an empty cell never reads as a change of nothing.
  #
  # Acceptance criteria:
  # - The line carries the size of each image the entry has, and there is no
  #   fold. A deletion still reads as one.
  test "an entry left out for its size says how large its values are" do
    omitted = &%{before_bytes: &1, after_bytes: &2, fits_alone: false}

    for {operation, sizes, lines} <- [
          {:update, omitted.(5_242_880, 104_857), [{:omitted, "5.0 MB", "103 KB"}]},
          {:upsert, omitted.(nil, 104_857), [{:omitted, nil, "103 KB"}]},
          {:delete, omitted.(1, nil), [:deleted, {:omitted, "1 KB", nil}]}
        ] do
      entry = %Entry{operation: operation, omitted: sizes}
      assert Change.build(entry) == %{lines: lines, values: []}
    end
  end

  # User story (P1):
  # As the operator reading a quote write in the journal with the privacy
  # mode on,
  # I want the closes inside its stored list hidden as well,
  # so that no price reaches the page inside a JSON value.
  test "a hidden field inside a stored list or map is the bar" do
    entry = %Entry{
      operation: :upsert,
      after: %{
        "security_id" => 5,
        "quotes" => [%{"date" => "2026-01-02", "close" => "88.12", "source" => "manual"}]
      }
    }

    PrivacyMode.put(true)
    masked = Change.build(entry).values
    {"quotes", "—", quotes} = List.keyfind(masked, "quotes", 0)
    html = Phoenix.HTML.safe_to_string(quotes)

    refute html =~ "88.12"
    refute html =~ "••••"
    assert html =~ "pf-mask"
    assert html =~ "2026-01-02"
    assert html =~ "manual"
    assert {"security_id", "—", "5"} in masked

    PrivacyMode.put(false)
    {"quotes", "—", text} = List.keyfind(Change.build(entry).values, "quotes", 0)
    assert text =~ ~s("close":"88.12")
  end

  # User story (P1):
  # As the owner who trusts the mode to grow with the schema,
  # I want every stored decimal field classified as hidden (an amount, a
  # price, a quantity) or shown (a ratio, a rate, a weight),
  # so that a new field cannot reach the journal unclassified.
  test "every stored decimal field is classified as hidden or shown" do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    fields =
      for module <- modules,
          Code.ensure_loaded?(module),
          function_exported?(module, :__schema__, 1),
          field <- module.__schema__(:fields),
          module.__schema__(:type, field) in [:decimal, {:array, :decimal}],
          uniq: true,
          do: Atom.to_string(field)

    assert fields != []
    hidden = Change.hidden_fields()
    shown = Change.shown_fields()

    unclassified = Enum.reject(fields, &(&1 in hidden or &1 in shown))
    assert unclassified == [], "unclassified decimal fields: #{inspect(unclassified)}"
    assert MapSet.disjoint?(MapSet.new(hidden), MapSet.new(shown))
  end
end
