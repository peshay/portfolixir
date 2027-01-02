defmodule PortfolixirWeb.FormatTest do
  use ExUnit.Case, async: true

  alias Phoenix.HTML.Safe
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # User story (#1149, Sprint 21 γ4; #1055; #1089 and #1060; Sprint 19 PR γ):
  # As the operator reading a figure on any page,
  # I want each kind of figure printed in one form, in my language,
  # so that numbers read naturally, the same figure reads the same on every
  # page, and a figure that shows zero never claims a direction.
  #
  # Acceptance criteria:
  # - German groups thousands with "." and writes a decimal comma, English the
  #   reverse; the sign of a loss stands before the grouped digits and is the
  #   true minus (U+2212), as wide as the plus (Sprint 46 F2; ADR-0062's third
  #   amendment of 2027-01-01, point 2). What code reads back never comes from
  #   here: an input's value is `DecimalInput.value/2`'s, with the hyphen, an
  #   attribute's `amount_attribute/1`'s.
  # - Money shows two decimals, a percent one; a decimal and a signed decimal
  #   the asked number of places; a native amount at least two places and every
  #   further digit it carries, so a fraction of a cent never reads as zero.
  # - A percent takes a fraction; `percentage/2` and its kin set its unit.
  # - The signed forms carry an explicit "+" for a gain.
  # - The sign is decided on the figure as displayed: one that rounds to zero
  #   reads without a sign from either side, Decimal's negative zero included.
  test "money: two decimals, no sign on a zero" do
    assert_figures(&Format.money/2, [
      # {figure, German, English}
      {"1234567.891", "1.234.567,89", "1,234,567.89"},
      {"4250", "4.250,00", "4,250.00"},
      {"-98765.4", "−98.765,40", "−98,765.40"},
      {"-1234.5", "−1.234,50", "−1,234.50"},
      {"0.5", "0,50", "0.50"},
      {"12", "12,00", "12.00"},
      {"0", "0,00", "0.00"},
      {"0.004", "0,00", "0.00"},
      {"0.005", "0,01", "0.01"},
      {"-0.005", "−0,01", "−0.01"},
      {"-0.0049", "0,00", "0.00"},
      {"-0", "0,00", "0.00"}
    ])
  end

  # User story:
  # As the operator whose allocation ring has room for a few characters,
  # I want its amounts short, with the digits that matter,
  # so that a large total stands inside the ring and is read at a glance.
  #
  # Acceptance criteria:
  # - Under 10,000 an amount reads to the cent, under a million in whole
  #   units, from there in millions with three digits, in the page's language.
  # - A loss keeps its sign; a missing value reads as an em dash.
  # - In the privacy mode it is the same placeholder as every other amount.
  test "short money: to the cent, in whole units, then in millions" do
    for {figure, de, en} <- [
          {"0", "0,00", "0.00"},
          {"9999.99", "9.999,99", "9,999.99"},
          {"10000", "10.000", "10,000"},
          {"863870.4", "863.870", "863,870"},
          {"999999.4", "999.999", "999,999"},
          {"1000000", "1,00 Mio.", "1.00m"},
          {"1749900.55", "1,75 Mio.", "1.75m"},
          {"-9337080", "−9,34 Mio.", "−9.34m"},
          {"18000000", "18,0 Mio.", "18.0m"},
          {"123456789", "123 Mio.", "123m"},
          {"1234567890", "1.235 Mio.", "1,235m"}
        ] do
      for {locale, text} <- [{"de", de}, {"en", en}] do
        drawn =
          Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
            Format.short_money(Decimal.new(figure))
          end)

        assert {figure, locale, drawn} == {figure, locale, text}
      end
    end

    assert Format.short_money(nil) == "—"
  end

  # User story (Sprint 46 F3; ADR-0062's third amendment of 2027-01-01, point 2):
  # As the operator who reads an overview,
  # I want its amounts in whole units,
  # so that I compare them without reading cents that decide nothing there.
  #
  # Acceptance criteria:
  # - An amount reads in whole units, half a unit rounded away from zero, in
  #   the page's language; its signed form carries a plus on a gain.
  # - It is the whole of the amount to the cent that stands in its tooltip, so an
  #   amount that is first rounded to the cent and one that is not read the same
  #   (1000.497, 1,000.50 in the tooltip, 1,001).
  # - The sign is the displayed one: an amount that rounds to zero has none,
  #   and `displayed_sign/2` at no places agrees with it.
  # - A missing value is an em dash; in the privacy mode the placeholder.
  test "whole money: no cents, and a sign only where a digit is left" do
    rows = [
      # {figure, German, English, signed German, displayed sign}
      {"1753898.12", "1.753.898", "1,753,898", "+1.753.898", :positive},
      {"142977.5", "142.978", "142,978", "+142.978", :positive},
      {"0.5", "1", "1", "+1", :positive},
      {"1000.497", "1.001", "1,001", "+1.001", :positive},
      {"0.49", "0", "0", "0", :zero},
      {"-0.497", "−1", "−1", "−1", :negative},
      {"0", "0", "0", "0", :zero},
      {"-0.49", "0", "0", "0", :zero},
      {"-0.5", "−1", "−1", "−1", :negative},
      {"-21930.4", "−21.930", "−21,930", "−21.930", :negative}
    ]

    assert_figures(
      &Format.whole_money/2,
      for({figure, de, en, _, _} <- rows, do: {figure, de, en})
    )

    for {figure, _de, _en, signed, sign} <- rows, figure = Decimal.new(figure) do
      assert Format.signed_whole_money(figure, "de") == signed
      assert Format.displayed_sign(figure, 0) == sign
    end
  end

  test "percent: a fraction in percent, one decimal, no sign on a zero" do
    assert_figures(&Format.percent/2, [
      {"0.185", "18,5", "18.5"},
      {"3", "300,0", "300.0"},
      {"-1.5", "−150,0", "−150.0"},
      {"12.3456", "1.234,6", "1,234.6"},
      {"-0.051", "−5,1", "−5.1"},
      {"0", "0,0", "0.0"},
      {"0.00004", "0,0", "0.0"},
      {"0.0005", "0,1", "0.1"},
      {"-0.0005", "−0,1", "−0.1"},
      {"-0.00049", "0,0", "0.0"},
      {"-0", "0,0", "0.0"}
    ])
  end

  test "signed percent: a plus on a gain, no sign on a zero" do
    assert_figures(&Format.signed_percent/2, [
      {"0.2707", "+27,1", "+27.1"},
      {"12.345", "+1.234,5", "+1,234.5"},
      {"-0.051", "−5,1", "−5.1"},
      {"0", "0,0", "0.0"},
      {"0.0004", "0,0", "0.0"},
      {"-0.0004", "0,0", "0.0"},
      {"0.0005", "+0,1", "+0.1"},
      {"-0.0005", "−0,1", "−0.1"}
    ])
  end

  # User story (Sprint 46 F2; ADR-0062's third amendment of 2027-01-01, point 2):
  # As the operator who reads percentages and percentage points on every page,
  # I want the unit beside the figure in one spelling, and never on a line of
  # its own,
  # so that one share does not read „9,0%“ here and „9,0 %“ there.
  #
  # Acceptance criteria:
  # - German sets a no-break space before „%“ and „Pp“; English sets "%" right
  #   after the figure and a no-break space before "pp".
  # - `percentage/2`, `signed_percentage/2`, `points/2` and `signed_points/2`
  #   take a fraction, as `percent/2`, and read the figure as it does.
  # - `in_percent/2` and `in_points/2` take a figure already formatted, for one
  #   that counts percent itself or shows other places than one.
  # - A missing value reads as an em dash, without a unit.
  test "a percentage and points with their unit" do
    assert_figures(&Format.percentage/2, [
      {"0.09", "9,0\u00A0%", "9.0%"},
      {"12.345", "1.234,5\u00A0%", "1,234.5%"},
      {"-0.0004", "0,0\u00A0%", "0.0%"}
    ])

    assert_figures(&Format.signed_percentage/2, [
      {"0.09", "+9,0\u00A0%", "+9.0%"},
      {"0", "0,0\u00A0%", "0.0%"}
    ])

    assert_figures(&Format.points/2, [{"0.02", "2,0\u00A0Pp", "2.0\u00A0pp"}])

    assert_figures(&Format.signed_points/2, [
      {"0.02", "+2,0\u00A0Pp", "+2.0\u00A0pp"},
      {"-0.0004", "0,0\u00A0Pp", "0.0\u00A0pp"}
    ])

    assert_figures(&Format.in_percent(Format.plain_exact(&1, &2), &2), [
      {"2.75", "2,75\u00A0%", "2.75%"}
    ])

    assert_figures(&Format.in_points(Format.plain_signed_decimal(&1, 1, &2), &2), [
      {"5", "+5,0\u00A0Pp", "+5.0\u00A0pp"}
    ])

    for with_unit <- [
          &Format.percentage/1,
          &Format.signed_percentage/1,
          &Format.points/1,
          &Format.signed_points/1,
          &Format.in_percent(Format.percent(&1)),
          &Format.in_points(Format.percent(&1))
        ],
        do: assert(with_unit.(nil) == "—")
  end

  # User story (Sprint 46 G; DESIGN.md → Figures: one set of rules, item 3):
  # As the operator reading a column of figures without their unit,
  # I want its head to name the unit as every other head does,
  # so that „Gewinn %“ and „Gewinn EUR“ beside it are not taken for each other.
  #
  # Acceptance criteria:
  # - The head is the name, a space it may break at, and the unit: "%", the
  #   page's "pp" or „Pp“, or a currency's code.
  test "a column's head with the unit its figures leave out" do
    for {locale, points} <- [{"de", "Abstand Pp"}, {"en", "Abstand pp"}] do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      assert Format.head("Abstand", :percent) == "Abstand %"
      assert Format.head("Abstand", :points) == points
      assert Format.head("Abstand", "CHF") == "Abstand CHF"
    end
  end

  test "decimal: the asked number of places, filled up or rounded" do
    assert_figures(&Format.decimal(&1, 2, &2), [
      {"1234.5", "1.234,50", "1,234.50"},
      {"1234.5678", "1.234,57", "1,234.57"},
      {"0.125", "0,13", "0.13"},
      {"0", "0,00", "0.00"}
    ])

    assert_figures(&Format.decimal(&1, 4, &2), [{"1234.5678", "1.234,5678", "1,234.5678"}])
  end

  test "a figure that rounds to zero has no sign, whichever function prints it" do
    for form <- [
          &Format.decimal(&1, 2, &2),
          &Format.plain_decimal(&1, 2, &2),
          &Format.plain_signed_decimal(&1, 2, &2)
        ],
        do: assert_figures(form, [{"-0.004", "0,00", "0.00"}, {"-0.005", "−0,01", "−0.01"}])
  end

  test "an attribute code reads keeps the hyphen" do
    assert Format.amount_attribute(Decimal.new("-1234.50")) == "-1234.50"
  end

  test "signed decimal: a plus on a gain, no sign on a zero" do
    assert_figures(&Format.signed_decimal(&1, 2, &2), [
      {"500", "+500,00", "+500.00"},
      {"1234.5", "+1.234,50", "+1,234.50"},
      {"-500", "−500,00", "−500.00"},
      {"-1234.5", "−1.234,50", "−1,234.50"},
      {"0", "0,00", "0.00"},
      {"0.004", "0,00", "0.00"},
      {"-0.004", "0,00", "0.00"},
      {"0.005", "+0,01", "+0.01"},
      {"-0.005", "−0,01", "−0.01"}
    ])
  end

  test "native amount: at least two places and every further digit" do
    assert_figures(&Format.native_amount/2, [
      {"2000", "2.000,00", "2,000.00"},
      {"2000.000000", "2.000,00", "2,000.00"},
      {"1850.5", "1.850,50", "1,850.50"},
      {"0.004", "0,004", "0.004"},
      {"-0.0015", "−0,0015", "−0.0015"}
    ])
  end

  # The colour of a gain or a loss follows this sign, so it agrees with the
  # digits on the screen.
  test "a figure's direction is the one it is displayed with" do
    for {figure, places, sign} <- [
          {"0.004", 2, :zero},
          {"-0.004", 2, :zero},
          {"0", 2, :zero},
          {"0.005", 2, :positive},
          {"-0.005", 2, :negative},
          {"0.004", 3, :positive}
        ] do
      assert Format.displayed_sign(Decimal.new(figure), places) == sign, "#{figure} at #{places}"
    end

    for {fraction, sign} <- [
          {"0.00004", :zero},
          {"-0.00049", :zero},
          {"0.0005", :positive},
          {"-0.0005", :negative}
        ] do
      assert Format.displayed_percent_sign(Decimal.new(fraction)) == sign, fraction
    end
  end

  # User story (E17 closing-act review, finding 10; Sprint 19 PR γ U3, board
  # 05; #1087):
  # As a German-speaking portfolio maintainer,
  # I want a date, a month and the instant a figure was computed to read in
  # my language's one form,
  # so that a German line holds no bare ISO date.
  #
  # Acceptance criteria:
  # - "de" renders DD.MM.YYYY, MM.YYYY and "DD.MM.YYYY HH:MM UTC", other
  #   locales the ISO forms.
  # - The day of a date plays no part in its month form; an instant is read in
  #   UTC, to the minute.
  test "dates, months and instants: dotted in German, ISO elsewhere" do
    for {format, value, de, en} <- [
          {:date, ~D[2026-07-22], "22.07.2026", "2026-07-22"},
          {:date, ~D[2026-01-05], "05.01.2026", "2026-01-05"},
          {:month, ~D[2026-10-22], "10.2026", "2026-10"},
          {:month, ~D[2026-10-01], "10.2026", "2026-10"},
          {:month, ~D[0219-03-07], "03.0219", "0219-03"},
          {:utc_instant, ~U[2026-10-04 00:09:41Z], "04.10.2026 00:09 UTC",
           "2026-10-04 00:09 UTC"},
          {:utc_instant, ~U[2026-10-04 23:59:00Z], "04.10.2026 23:59 UTC", "2026-10-04 23:59 UTC"}
        ] do
      name = "#{format} of #{value}"
      assert apply(Format, format, [value, "de"]) == de, name
      assert apply(Format, format, [value, "en"]) == en, name
    end
  end

  # User story (#1503):
  # As the operator choosing a file or reading how large a stored value is,
  # I want one form for a size, a small one never said as none,
  # so that the same size reads the same wherever it stands.
  test "a size in bytes: whole kilobytes, rounded up, then megabytes" do
    for {bytes, text} <- [
          {0, "1 KB"},
          {1, "1 KB"},
          {1024, "1 KB"},
          {1025, "2 KB"},
          {1_048_575, "1024 KB"},
          {1_048_576, "1.0 MB"},
          {5_000_000, "4.8 MB"}
        ] do
      assert Format.file_size(bytes) == text, "#{bytes} bytes"
    end
  end

  # User story (#1517):
  # As the operator reading how many bookings a filter keeps,
  # I want a count's thousands grouped as an amount's are, and the count itself
  # in the privacy mode too,
  # so that 12.000 is not taken for 1.200, and a count is not hidden as if it
  # were money.
  test "a count: its thousands grouped, also in the privacy mode" do
    for hidden <- [false, true] do
      PrivacyMode.put(hidden)

      for {count, de, en} <- [
            {0, "0", "0"},
            {999, "999", "999"},
            {1302, "1.302", "1,302"},
            {1_234_567, "1.234.567", "1,234,567"}
          ] do
        assert {hidden, Format.count(count, "de")} == {hidden, de}
        assert {hidden, Format.count(count, "en")} == {hidden, en}
      end
    end
  end

  test "without a given locale every form follows the page's language" do
    figure = Decimal.new("1234.5")

    forms = fn ->
      [
        Format.money(figure),
        Format.percent(figure),
        Format.signed_percent(figure),
        Format.decimal(figure, 2),
        Format.signed_decimal(figure, 2),
        Format.native_amount(figure),
        Format.exact(figure),
        Format.file_size(1_572_864),
        Format.count(1302),
        Format.date(~D[2026-01-05]),
        Format.month(~D[2026-01-05]),
        Format.utc_instant(~U[2026-01-05 07:30:00Z])
      ]
    end

    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    assert forms.() == [
             "1.234,50",
             "123.450,0",
             "+123.450,0",
             "1.234,50",
             "+1.234,50",
             "1.234,50",
             "1.234,5",
             "1,5 MB",
             "1.302",
             "05.01.2026",
             "01.2026",
             "05.01.2026 07:30 UTC"
           ]

    Gettext.put_locale(PortfolixirWeb.Gettext, "en")

    assert forms.() == [
             "1,234.50",
             "123,450.0",
             "+123,450.0",
             "1,234.50",
             "+1,234.50",
             "1,234.50",
             "1,234.5",
             "1.5 MB",
             "1,302",
             "2026-01-05",
             "2026-01",
             "2026-01-05 07:30 UTC"
           ]
  end

  test "what is no figure or no date reads as an em dash, and has no direction" do
    for value <- [nil, "0.1"] do
      assert Format.money(value) == "—"
      assert Format.percent(value) == "—"
      assert Format.signed_percent(value) == "—"
      assert Format.decimal(value, 2) == "—"
      assert Format.signed_decimal(value, 2) == "—"
      assert Format.whole_money(value) == "—"
      assert Format.signed_whole_money(value) == "—"
      assert Format.native_amount(value) == "—"
      assert Format.date(value) == "—"
      assert Format.month(value) == "—"
      assert Format.utc_instant(value) == "—"
      assert Format.displayed_sign(value, 2) == nil
      assert Format.displayed_percent_sign(value) == nil
    end
  end

  # User story (Sprint 26 P1, I22, FR-51; plan D-4, D-5; board 01, look C):
  # As the operator showing my portfolio on a screen others can see,
  # I want every amount and every quantity hidden while the privacy mode is on,
  # so that neither the figure nor its length can be read off the page.
  #
  # Acceptance criteria:
  # - In the mode, money/2, native_amount/2, exact/2, decimal/3 and
  #   signed_decimal/3 render one constant placeholder, the same for any
  #   value and any locale, holding no digit.
  # - The placeholder renders as look C's bar (`pf-mask`) with an
  #   accessible name and no text, and reads as a digit-free text where a
  #   string is needed (an interpolation, a JSON payload).
  # - Percentages (percent/2, signed_percent/2) and the plain forms for a
  #   figure that is no amount (a ratio, a rate) stay; a missing value still
  #   reads as an em dash.
  # - Off, every formatter renders the figure as before.
  test "in the privacy mode every amount and quantity is one constant placeholder" do
    # Set for the process that renders, here the test's own.
    PrivacyMode.put(true)

    big = Decimal.new("88307.02")
    small = Decimal.new("-19.5")

    masked = [
      Format.money(big, "de"),
      Format.money(small, "en"),
      Format.short_money(big),
      Format.short_money(Decimal.new("18000000")),
      Format.whole_money(big),
      Format.signed_whole_money(small),
      Format.native_amount(big),
      Format.exact(Decimal.new("30")),
      Format.decimal(big, 2),
      Format.decimal(Decimal.new("0"), 4),
      Format.signed_decimal(small, 2)
    ]

    assert [bar] =
             masked
             |> Enum.map(&(&1 |> Safe.to_iodata() |> IO.iodata_to_binary()))
             |> Enum.uniq()

    assert bar =~ "pf-mask"
    assert bar =~ "aria-label"
    refute bar =~ ~r/\d/

    assert [text] = masked |> Enum.map(&to_string/1) |> Enum.uniq()
    refute text =~ ~r/\d/
    assert Jason.encode!(%{"a" => Format.money(big)}) == Jason.encode!(%{"a" => text})
    refute "#{Format.money(big)} EUR" =~ ~r/\d/

    assert Format.percent(Decimal.new("0.185"), "de") == "18,5"
    assert Format.signed_percent(Decimal.new("0.09"), "de") == "+9,0"
    assert Format.plain_decimal(Decimal.new("1.0912"), 2, "de") == "1,09"
    assert Format.plain_signed_decimal(Decimal.new("12.34"), 1, "de") == "+12,3"
    assert Format.plain_exact(Decimal.new("1.08"), "de") == "1,08"
    assert Format.money(nil) == "—"
    assert Format.decimal(nil, 2) == "—"

    PrivacyMode.put(false)
    assert Format.money(big, "de") == "88.307,02"
    assert Format.signed_decimal(small, 2, "en") == "−19.50"
    assert Format.exact(Decimal.new("30"), "en") == "30"
  end

  # User story (#1073):
  # As the operator who books fine prices, a penny stock or a token priced
  # in fractions of a cent,
  # I want a price with the digits it was stored with, but not the residue
  # of a division,
  # so that 41,1234 does not read 41,12, and 0,000045 never reads zero.
  #
  # Acceptance criteria:
  # - A figure keeps two to four decimal places, trailing zeros trimmed.
  # - Under 1 it keeps three significant digits, however small.
  test "stored_figure/1 keeps the stored digits up to four places" do
    for {stored, german, english} <- [
          {"41.1234", "41,1234", "41.1234"},
          {"24", "24,00", "24.00"},
          {"24.500000", "24,50", "24.50"},
          {"1500", "1.500,00", "1,500.00"},
          {"72.621176", "72,6212", "72.6212"},
          {"1.000045", "1,0000", "1.0000"},
          {"0.12345", "0,1235", "0.1235"},
          {"0.001234", "0,00123", "0.00123"},
          {"0.000045", "0,000045", "0.000045"},
          {"-0.000045", "−0,000045", "−0.000045"},
          {"0", "0,00", "0.00"}
        ] do
      figure = Decimal.new(stored)
      assert in_locale("de", fn -> Format.stored_figure(figure) end) == german
      assert in_locale("en", fn -> Format.stored_figure(figure) end) == english
    end

    assert Format.stored_figure(nil) == "—"
  end

  # Each row {figure, German, English} in both languages; a failure lists the
  # wrong ones with what each gave.
  defp assert_figures(format, rows) do
    wrong =
      for {figure, de, en} <- rows,
          {locale, text} <- [{"de", de}, {"en", en}],
          (got = format.(Decimal.new(figure), locale)) != text,
          do: {figure, locale, got}

    assert wrong == []
  end

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)
end
