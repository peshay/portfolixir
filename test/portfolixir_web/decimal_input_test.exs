defmodule PortfolixirWeb.DecimalInputTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.DecimalInput

  # User story (#869, numeric half; board ux-design-2026-09-24/05-numeric-inputs):
  # As the operator typing a figure into any decimal field of the app,
  # I want the field to show its value in my page's language and to read back
  # what I typed by one rule,
  # so that a German page never mixes "242,00" with "1.061404" and no figure
  # is silently stored a thousand times too small or too large.
  #
  # Acceptance criteria:
  # - A value renders with the page's decimal separator — a comma in German, a
  #   point in English — never with a thousands separator, and with the
  #   caller's digits unchanged.
  # - Typed text renders back exactly as typed.
  # - The page's own separator is always the decimal separator. The other
  #   language's separator is read as one too, unless the figure has the shape
  #   of a thousands group ("1.664" on a German page, "1,664" on an English
  #   one) — that reads two ways and is refused, never guessed.
  # - A figure carrying two separators ("1.664,40", "1,664.40", "1.234.567")
  #   is refused as ambiguous; anything that is not a plain decimal
  #   ("1e3", "NaN", "12 5", "abc") is refused as invalid.
  # - A figure grouped in threes with a space, a no-break space, a narrow
  #   no-break space, a thin space or an apostrophe ("1 664,40", "1'664.40",
  #   "12 000") is a thousands-separated figure too: it is refused with the
  #   same "enter it without a thousands separator" reason, not the generic
  #   "is invalid" that names no fix (review round DC-C5).
  # - Every rendered value parses back to the same Decimal in its own locale.
  # - A field's value keeps the hyphen, and a figure copied from a page, which
  #   writes the true minus, reads as typed with one (Sprint 46 F2).
  test "a value is shown with the page's decimal separator, its digits unchanged" do
    assert_rows(
      [
        {Decimal.new("1664.40"), "de", "1664,40"},
        {Decimal.new("1664.40"), "en", "1664.40"},
        {Decimal.new("1234567.89"), "de", "1234567,89"},
        {Decimal.new("1234567.89"), "en", "1234567.89"},
        {Decimal.new("-2.5"), "de", "-2,5"},
        {Decimal.new("-2.5"), "en", "-2.5"},
        {Decimal.new("1664"), "de", "1664"},
        {Decimal.new("45.6"), "de", "45,6"},
        {Decimal.new("45.60"), "de", "45,60"},
        {Decimal.new("0.913459"), "de", "0,913459"},
        {Decimal.new("0.1234567891"), "en", "0.1234567891"},
        {1664, "de", "1664"},
        # Typed text stands as typed, whichever separator it carries.
        {"45.60", "de", "45.60"},
        {"1,5", "en", "1,5"},
        {nil, "de", ""}
      ],
      &DecimalInput.value/2
    )
  end

  test "without a given locale the page's language decides the separator" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    assert DecimalInput.value(Decimal.new("7.5")) == "7,5"
    assert DecimalInput.parse("1,664") == {:ok, Decimal.new("1.664")}

    Gettext.put_locale(PortfolixirWeb.Gettext, "en")
    assert DecimalInput.value(Decimal.new("7.5")) == "7.5"
    assert DecimalInput.parse("1.664") == {:ok, Decimal.new("1.664")}
  end

  test "a figure is read with the page's separator, or the other one where it reads one way" do
    assert_rows(
      [
        {"1664,40", "de", "1664.40"},
        {"0,913459", "de", "0.913459"},
        {"1,664", "de", "1.664"},
        {"-2,5", "de", "-2.5"},
        {"\u22122,5", "de", "-2.5"},
        {"\u2212.5", "en", "-0.5"},
        {",5", "de", "0.5"},
        {"-,5", "de", "-0.5"},
        {"  12,50 ", "de", "12.50"},
        {"1664.40", "en", "1664.40"},
        {"0.913459", "en", "0.913459"},
        {"1.664", "en", "1.664"},
        {"+3", "en", "3"},
        {"+.5", "en", "0.5"},
        # The other language's separator, where no thousands group is possible.
        {"45.60", "de", "45.60"},
        {"0.125", "de", "0.125"},
        {"1664.40", "de", "1664.40"},
        {"12.5", "de", "12.5"},
        {"45,60", "en", "45.60"},
        {"0,125", "en", "0.125"},
        {"2,5", "en", "2.5"}
      ],
      fn text, locale ->
        with {:ok, decimal} <- DecimalInput.parse(text, locale),
             do: Decimal.to_string(decimal, :normal)
      end
    )
  end

  test "a figure that reads two ways or carries thousands is ambiguous, never guessed" do
    of_one_page = [
      {"1.664", "de"},
      {"12.500", "de"},
      {"-999.999", "de"},
      {"1,664", "en"},
      {"10,000", "en"}
    ]

    # Two separators, and groups of three set off by a space, a no-break,
    # narrow no-break or thin space, or an apostrophe.
    of_both_pages = [
      "1.664,40",
      "1,664.40",
      "1.234.567",
      "1,2,3",
      "1 664,40",
      "1\u00A0664,40",
      "1\u202F664,40",
      "1\u2009664,40",
      "1'664.40",
      "1\u2019664.40",
      "12 000",
      "-1 234 567",
      "1 664.4"
    ]

    of_both_pages = for text <- of_both_pages, locale <- ["de", "en"], do: {text, locale}

    rows =
      for {text, locale} <- of_one_page ++ of_both_pages,
          do: {text, locale, {:error, :ambiguous}}

    assert_rows(rows, &DecimalInput.parse/2)
  end

  test "anything but a plain decimal is invalid on either page" do
    texts = [
      "abc",
      "1e3",
      "NaN",
      "Infinity",
      "12 5",
      "1 2,5",
      "1  664",
      "1.",
      "5,",
      "--1",
      "1-",
      "٣",
      # Longer than a figure may be.
      String.duplicate("9", 41)
    ]

    rows = for text <- texts, locale <- ["de", "en"], do: {text, locale, {:error, :invalid}}
    assert_rows(rows, &DecimalInput.parse/2)
  end

  test "a blank field is blank, not zero and not an error" do
    rows = for text <- ["", "   ", nil], locale <- ["de", "en"], do: {text, locale, :blank}
    assert_rows(rows, &DecimalInput.parse/2)
  end

  # User story (integration of #869 with E25 S4, F17):
  # As the operator whose figure reaches a writer through this rule,
  # I want it read by the same finite-decimal parser every writer and query
  # parser shares,
  # so that the locale rule never becomes a second, looser way in.
  #
  # Acceptance criteria:
  # - A Decimal handed in that is not finite (`NaN`, `Infinity`) is invalid,
  #   at parse and at a form's boundary; a finite one passes through, so a
  #   parsed map can be parsed again.
  test "a Decimal handed in passes unchanged when it is finite, and is invalid otherwise" do
    assert DecimalInput.parse(Decimal.new("1.664"), "de") == {:ok, Decimal.new("1.664")}

    for raw <- ["NaN", "Infinity", "-Infinity"] do
      assert DecimalInput.parse(Decimal.new(raw), "en") == {:error, :invalid}, raw

      assert {:error, %{"amount" => _message}} =
               DecimalInput.cast(%{"amount" => Decimal.new(raw)}, ["amount"], "en"),
             raw
    end
  end

  test "every rendered value reads back to the same Decimal in its own locale" do
    for locale <- ["de", "en"],
        raw <- ["1664.40", "1.664", "0.913459", "-2.5", "1234567.89", "0", "12.500"] do
      decimal = Decimal.new(raw)
      assert {:ok, back} = DecimalInput.parse(DecimalInput.value(decimal, locale), locale)
      assert Decimal.equal?(back, decimal), "#{raw} on a #{locale} page"
    end
  end

  describe "cast/3 at a form's boundary" do
    test "parses the named fields to Decimals and leaves every other key alone" do
      params = %{"quantity" => "2,5", "price" => "100.50", "fees" => "", "notes" => "1,664"}

      assert DecimalInput.cast(params, ~w(quantity price fees missing), "de") ==
               {:ok,
                %{
                  "quantity" => Decimal.new("2.5"),
                  "price" => Decimal.new("100.50"),
                  "fees" => "",
                  "notes" => "1,664"
                }}
    end

    test "names every refused field with the reason in the page's language" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert DecimalInput.cast(
               %{"quantity" => "1.664", "price" => "abc", "fees" => "1 664,40", "taxes" => "1"},
               ~w(quantity price fees taxes)
             ) ==
               {:error,
                %{
                  "quantity" => "ist mehrdeutig: ohne Tausendertrennzeichen eingeben",
                  "price" => "ist ungültig",
                  "fees" => "ist mehrdeutig: ohne Tausendertrennzeichen eingeben"
                }}
    end
  end

  # Every row of {value, locale, expected}; a failure lists the wrong ones
  # with what each gave.
  defp assert_rows(rows, fun) do
    wrong =
      for {value, locale, expected} <- rows,
          (got = fun.(value, locale)) != expected,
          do: {value, locale, got}

    assert wrong == []
  end
end
