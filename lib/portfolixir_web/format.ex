defmodule PortfolixirWeb.Format do
  @moduledoc """
  Locale-aware number formatting for the web layer.

  German shows `1.234.567,89` (dot as thousands separator, comma for cents);
  English shows `1,234,567.89`. Money is always rendered with exactly two
  decimal places, percentages with one. The locale defaults to the current
  gettext locale, so LiveViews mounted through `PortfolixirWeb.LiveLocale`
  format numbers in the user's chosen language automatically.

  Formatting is a display concern — values stay full-precision `Decimal`
  everywhere else (ADR-0003); rounding happens only here.

  **One spelling** (ADR-0062's third amendment of 2027-01-01, point 2): the sign
  of a loss is the true minus (U+2212), as wide as the plus, and a percentage and
  points carry their unit from here (`percentage/2`, `points/2`, `in_percent/2`),
  never from a template. What code reads back takes no figure from this module:
  an input's value comes from `PortfolixirWeb.DecimalInput.value/2`, an
  attribute's from `amount_attribute/1`, and a coordinate, an export and an API
  or MCP payload write the plain decimal, all with the hyphen.

  **The privacy mode** (Sprint 26 P1, I22; `PortfolixirWeb.PrivacyMode`):
  while it is on for the rendering process, `money/2`, `whole_money/2`,
  `native_amount/2`, `exact/2`, `decimal/3` and `signed_decimal/3` return the one constant
  placeholder instead of the figure, whatever it is — they render amounts
  and quantities, so they hide unless told otherwise. A figure that is no
  amount and no quantity (a ratio, a rate, a percent axis, a size) is
  formatted with `plain_exact/2`, `plain_decimal/3` or
  `plain_signed_decimal/3`, which stay; `percent/2` and `signed_percent/2`
  stay too. A missing value reads as an em dash either way.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.PrivacyMode

  # The true minus (U+2212), as wide as the plus.
  @minus "\u2212"

  @doc """
  Formats a Decimal as a money amount with two decimals, e.g. `1.234,50` (de)
  or `1,234.50` (en). Non-numbers render as an em dash.

  A value that rounds to zero reads without a sign from either side: `-0.004`
  reads `0,00`, never `−0,00` (#1149; the signed forms' rule, `signed_text/2`).
  """
  def money(value, locale \\ nil)

  def money(%Decimal{} = value, locale), do: amount(value, 2, locale)

  def money(_value, _locale), do: "—"

  defp amount(value, places, locale) do
    if PrivacyMode.on?() do
      PrivacyMode.hidden()
    else
      value
      |> Decimal.round(places)
      |> unsigned_zero()
      |> Decimal.to_string(:normal)
      |> localize(locale || current_locale())
    end
  end

  @doc """
  An amount for a place with room for a few characters, such as the hole of
  the allocation's ring: to the cent under 10,000, in whole units under a
  million, and from there in millions with three digits, `1,75 Mio.` (de) or
  `1.75m` (en), `17,5 Mio.`, `175 Mio.`. It follows the page's language, and
  the amount to the cent is to stand elsewhere on the same page.
  """
  @spec short_money(term()) :: String.t() | PrivacyMode.Hidden.t()
  def short_money(%Decimal{} = value) do
    size = Decimal.abs(value)

    cond do
      PrivacyMode.on?() or Decimal.lt?(size, 10_000) -> money(value)
      Decimal.lt?(size, 1_000_000) -> whole_money(value)
      Decimal.lt?(size, 10_000_000) -> millions(value, 2)
      Decimal.lt?(size, 100_000_000) -> millions(value, 1)
      true -> millions(value, 0)
    end
  end

  def short_money(value), do: money(value)

  defp millions(value, places) do
    pgettext("an amount in millions", "%{amount}m",
      amount: value |> Decimal.div(1_000_000) |> decimal(places)
    )
  end

  @doc """
  An amount in whole units, for an overview (ADR-0062's third amendment of
  2027-01-01, point 2: no cents there), e.g. `1.753.898` (de) or `1,753,898`
  (en). The exact amount is to stand within reach: `Dashboard.Figures`
  draws the two together (`whole_amount/1`). It is the whole of that exact
  amount, so it is rounded to the cent first: 1000.497 is 1,000.50 there and
  1,001 here, as a figure that comes rounded to the cent reads. Otherwise as
  `money/2`.
  """
  @spec whole_money(term(), String.t() | nil) :: String.t() | PrivacyMode.Hidden.t()
  def whole_money(value, locale \\ nil)
  def whole_money(%Decimal{} = value, locale), do: value |> whole() |> amount(0, locale)
  def whole_money(_value, _locale), do: "—"

  @doc """
  `whole_money/2` with the sign it is displayed with (`displayed_sign/2` at no
  places): `+142.978`, and `0` from either side for under half a unit.
  """
  @spec signed_whole_money(term(), String.t() | nil) :: String.t() | PrivacyMode.Hidden.t()
  def signed_whole_money(value, locale \\ nil)

  def signed_whole_money(%Decimal{} = value, locale),
    do: value |> whole() |> signed_decimal(0, locale)

  def signed_whole_money(_value, _locale), do: "—"

  defp whole(value), do: value |> Decimal.round(2) |> Decimal.round(0)

  @doc """
  An amount as a machine-readable attribute value (a bar's total, a band's
  end), the plain decimal string; `nil` while the privacy mode is on, so the
  attribute is left out of the page (Sprint 26 P1), and `nil` for a
  non-number.
  """
  @spec amount_attribute(term()) :: String.t() | nil
  def amount_attribute(%Decimal{} = value) do
    if PrivacyMode.on?(), do: nil, else: Decimal.to_string(value, :normal)
  end

  def amount_attribute(_value), do: nil

  @doc """
  A sentence that quotes figures as a source wrote them — an import's row
  warning, with the `figures` its parser names (`Portfolixir.Imports.Preview`)
  — as the privacy mode shows it: while the mode is on, each figure,
  wherever the sentence holds it, is the stand-in text, which a template
  draws as the bar (`PrivacyMode.html/1`) and a clipboard keeps as text
  (it holds no markup); otherwise the sentence as it is. The figures are
  whole texts, never re-formatted, so the sentence off the mode reads as the
  file wrote it (Sprint 26 I22, fix round of the closing act).
  """
  @spec figures_in(String.t(), [String.t()]) :: String.t()
  def figures_in(text, figures) when is_binary(text) and is_list(figures) do
    if PrivacyMode.on?() and figures != [],
      do: String.replace(text, figures, PrivacyMode.text()),
      else: text
  end

  @doc """
  Formats a Decimal fraction as a percentage with one decimal, e.g. `0.185`
  → `18,5` (de) / `18.5` (en), for a column whose head carries the unit;
  `percentage/2` sets it.

  A fraction that rounds to `0,0` reads without a sign from either side,
  never `−0,0` (#1149), as `money/2`.
  """
  def percent(value, locale \\ nil)

  def percent(%Decimal{} = value, locale) do
    value
    |> percent_as_displayed()
    |> unsigned_zero()
    |> Decimal.to_string(:normal)
    |> localize(locale || current_locale())
  end

  def percent(_value, _locale), do: "—"

  @doc """
  Formats a Decimal with locale separators and **without rounding**: every
  stored digit is kept. For a surface that is the human read of an API
  payload, where rounding would make the page and the payload disagree while
  a missing thousands separator only makes the page harder to read.
  """
  def exact(value, locale \\ nil)

  def exact(%Decimal{} = value, locale) do
    if PrivacyMode.on?(), do: PrivacyMode.hidden(), else: plain_exact(value, locale)
  end

  def exact(_value, _locale), do: "—"

  @doc """
  `exact/2` for a figure that is no amount and no quantity (a rate, a
  coupon in percent): it stays in the privacy mode.
  """
  def plain_exact(value, locale \\ nil)

  def plain_exact(%Decimal{} = value, locale) do
    value
    |> Decimal.normalize()
    |> Decimal.to_string(:normal)
    |> localize(locale || current_locale())
  end

  def plain_exact(_value, _locale), do: "—"

  @doc """
  Formats a Decimal with the given number of decimal places, applying locale
  separators. E.g. `Decimal.new("1234.5")` with `places: 2` → `"1.234,50"` (de)
  or `"1,234.50"` (en). Non-numbers render as an em dash.
  """
  def decimal(value, places, locale \\ nil)

  def decimal(%Decimal{} = value, places, locale) do
    if PrivacyMode.on?(),
      do: PrivacyMode.hidden(),
      else: plain_decimal(value, places, locale)
  end

  def decimal(_value, _places, _locale), do: "—"

  @doc """
  `decimal/3` for a figure that is no amount and no quantity (a ratio, a
  rate, a correlation, a count of years, a file size): it stays in the
  privacy mode.
  """
  def plain_decimal(value, places, locale \\ nil)

  def plain_decimal(%Decimal{} = value, places, locale) do
    value
    |> Decimal.round(places)
    |> unsigned_zero()
    |> Decimal.to_string(:normal)
    |> localize(locale || current_locale())
  end

  def plain_decimal(_value, _places, _locale), do: "—"

  @doc """
  A whole number of things, its thousands grouped: `12000` → `"12.000"` (de).
  It counts and is no amount, so it stays in the privacy mode, as
  `plain_decimal/3` does.
  """
  @spec count(integer(), String.t() | nil) :: String.t()
  def count(number, locale \\ nil) when is_integer(number),
    do: number |> Integer.to_string() |> localize(locale || current_locale())

  @doc """
  Formats a native amount — a balance no rate converts — with at least two
  decimal places and every further digit it carries, applying locale
  separators: `2000` → `"2.000,00"` (de), `0.004` → `"0,004"`. Trailing
  zeros of a stored scale add nothing. Non-numbers render as an em dash.
  """
  def native_amount(value, locale \\ nil)

  def native_amount(%Decimal{} = value, locale) do
    if PrivacyMode.on?() do
      PrivacyMode.hidden()
    else
      %Decimal{exp: exp} = Decimal.normalize(value)
      plain_decimal(value, max(2, -exp), locale)
    end
  end

  def native_amount(_value, _locale), do: "—"

  @doc """
  A stored figure with the digits it was stored with, up to four decimal
  places — trailing zeros trimmed, at least two places — never rounded to
  two (the closing act, R10c): a price of 41.1234 reads 41.1234, an amount
  of 1500 1,500.00. *Amended 2026-10-07 (the γ closing act, edge-case
  hunter #2):* at most four places, so a price the PP JSON importer derived
  as amount ÷ shares at the column's scale 6 reads 72.6212, not 72.621176.

  *Amended again 2026-10-07 (the closing act's cascade, layer 2):* a figure
  under 1 keeps at least three significant digits — its stored digits up to
  two places past its first non-zero one, never fewer than four — so a
  stored 0.000045 reads 0.000045, not "0.0000", and 0.001234 reads
  0.00123. No non-zero figure prints as zero.

  The notes drawer's facts, the history's Price column, the phone row's size
  and the security's Transaktionen tab read it (#1073). Decimal throughout:
  the scale comes from the normalized value, and only a place past the
  cap is rounded.
  """
  def stored_figure(%Decimal{} = value) do
    %Decimal{coef: coef, exp: exp} = Decimal.normalize(value)
    stored = max(-exp, 0)

    # The first non-zero decimal place of a figure under 1 (5 for 0.000045),
    # else 0: the cap reaches two places past it.
    first =
      if coef != 0 and Decimal.lt?(Decimal.abs(value), 1),
        do: -(exp + length(Integer.digits(coef))) + 1,
        else: 0

    decimal(value, max(2, min(stored, max(4, first + 2))))
  end

  def stored_figure(value), do: decimal(value, 2)

  @doc """
  A quantity in its own scale under the locale's separators (#786): "0,05",
  "30", "1.000", never the stored twelve-place scale. None reads empty.
  """
  def quantity(nil), do: ""

  def quantity(%Decimal{} = quantity) do
    normalized = Decimal.normalize(quantity)
    places = normalized.exp |> Kernel.-() |> max(0) |> min(8)
    decimal(normalized, places)
  end

  @doc """
  The count a quantity's plural follows: one unit is a unit, any other
  quantity — a fraction included — is units (U1 closing act, R10b). In the
  privacy mode the quantity is hidden, and so is whether it is one: every
  quantity is units (the privacy lens of the Sprint 26 closing act).
  """
  def plural_count(%Decimal{} = quantity) do
    if Decimal.equal?(quantity, 1) and not PrivacyMode.on?(), do: 1, else: 2
  end

  @doc """
  Formats a Decimal with the given number of decimal places, prepending a `+`
  sign for positive values. Applies locale separators. Non-numbers render as
  an em dash.

  The sign is the one the displayed figure has (`displayed_sign/2`): a value
  that rounds to zero reads without a sign from either side, `-0.004` at two
  places as `0,00`, never `−0,00`.
  """
  def signed_decimal(value, places, locale \\ nil)

  def signed_decimal(%Decimal{} = value, places, locale) do
    if PrivacyMode.on?(),
      do: PrivacyMode.hidden(),
      else: plain_signed_decimal(value, places, locale)
  end

  def signed_decimal(_value, _places, _locale), do: "—"

  @doc """
  `signed_decimal/3` for a figure that is no amount and no quantity (a
  change in percent or percentage points, on an axis or a rule): it stays
  in the privacy mode.
  """
  def plain_signed_decimal(value, places, locale \\ nil)

  def plain_signed_decimal(%Decimal{} = value, places, locale) do
    value
    |> Decimal.round(places)
    |> signed_text(locale || current_locale())
  end

  def plain_signed_decimal(_value, _places, _locale), do: "—"

  @doc """
  Formats a Decimal fraction as a signed percentage with one decimal, e.g.
  `0.2707` → `+27,1` (de) / `+27.1` (en), `-0.051` → `−5,1`, without its
  unit, as `percent/2`.

  The sign is the one the displayed figure has (`displayed_percent_sign/1`),
  as its gain/loss colour is: a positive value carries an explicit `+`, a
  negative one its `−`, and a value that rounds to `0,0` from either side
  none — never `+0,0` or `−0,0` (the trades surfaces' form, issues 1089 and
  1060). Non-numbers render as an em dash.
  """
  def signed_percent(value, locale \\ nil)

  def signed_percent(%Decimal{} = value, locale) do
    value
    |> percent_as_displayed()
    |> signed_text(locale || current_locale())
  end

  def signed_percent(_value, _locale), do: "—"

  @doc """
  `percent/2` with its unit (ADR-0062's third amendment of 2027-01-01, point 2):
  „9,0 %“ with a no-break space in German, "9.0%" in English. For a figure that
  stands alone; a column whose head carries the unit takes `percent/2`.
  """
  @spec percentage(term(), String.t() | nil) :: String.t()
  def percentage(value, locale \\ nil), do: value |> percent(locale) |> in_percent(locale)

  @doc "`signed_percent/2` with its unit, as `percentage/2`: „+9,0 %“."
  @spec signed_percentage(term(), String.t() | nil) :: String.t()
  def signed_percentage(value, locale \\ nil),
    do: value |> signed_percent(locale) |> in_percent(locale)

  @doc """
  A fraction as percentage points with their unit, one decimal: `0.02` reads
  „2,0 Pp“ (de) or "2.0 pp" (en), with a no-break space in both.
  """
  @spec points(term(), String.t() | nil) :: String.t()
  def points(value, locale \\ nil), do: value |> percent(locale) |> in_points(locale)

  @doc "`points/2` with the sign it is displayed with: „+2,0 Pp“."
  @spec signed_points(term(), String.t() | nil) :: String.t()
  def signed_points(value, locale \\ nil),
    do: value |> signed_percent(locale) |> in_points(locale)

  @doc """
  A formatted figure with the percent sign as the locale writes it, for one that
  counts percent itself or shows other places than one: `in_percent("2,75")`
  reads „2,75 %“ in German. The em dash of a missing value stays alone. No page
  writes the sign itself.
  """
  @spec in_percent(String.t(), String.t() | nil) :: String.t()
  def in_percent(figure, locale \\ nil),
    do: with_unit(figure, if((locale || current_locale()) == "de", do: "\u00A0%", else: "%"))

  @doc "`in_percent/2` for percentage points: „5,0 Pp“ (de), \"5.0 pp\" (en)."
  @spec in_points(String.t(), String.t() | nil) :: String.t()
  def in_points(figure, locale \\ nil),
    do:
      with_unit(
        figure,
        if((locale || current_locale()) == "de", do: "\u00A0Pp", else: "\u00A0pp")
      )

  @doc """
  The head of a column, or a figure's name, with the unit its figures leave out:
  „Gewinn %“, „Überrendite Pp“, „Gewinn EUR“ (DESIGN.md → Figures: one set of
  rules, item 3). The space is one a narrow head breaks at.
  """
  @spec head(String.t(), :percent | :points | String.t()) :: String.t()
  def head(name, :percent), do: name <> " %"
  def head(name, :points), do: name <> if(current_locale() == "de", do: " Pp", else: " pp")
  def head(name, currency) when is_binary(currency), do: name <> " " <> currency

  defp with_unit("—", _unit), do: "—"
  defp with_unit(figure, unit), do: figure <> unit

  @doc """
  The sign a Decimal shows once rounded to `places` decimals, the precision
  it is displayed at: `:positive`, `:negative` or `:zero`; `nil` for a
  non-number.

  A signed figure takes its sign and its gain/loss colour from here, so the
  two agree with the digits on the screen: a value that rounds to zero is
  directionless — no sign, no gain or loss colour — even when the stored
  value is a fraction of a cent above or below it.
  """
  def displayed_sign(%Decimal{} = value, 0), do: value |> whole() |> sign()
  def displayed_sign(%Decimal{} = value, places), do: value |> Decimal.round(places) |> sign()
  def displayed_sign(_value, _places), do: nil

  @doc """
  The sign a Decimal fraction shows as a one-decimal percent (`percent/2`,
  `signed_percent/2`): `:positive`, `:negative` or `:zero`; `nil` for a
  non-number. See `displayed_sign/2`.
  """
  def displayed_percent_sign(%Decimal{} = value), do: value |> percent_as_displayed() |> sign()
  def displayed_percent_sign(_value), do: nil

  @doc """
  Formats a date under the locale: German reads `22.07.2026`, every other
  locale keeps the unambiguous ISO form `2026-07-22`. Non-dates render as an
  em dash.
  """
  def date(value, locale \\ nil)

  def date(%Date{} = value, locale) do
    case locale || current_locale() do
      "de" -> Calendar.strftime(value, "%d.%m.%Y")
      _locale -> Date.to_iso8601(value)
    end
  end

  def date(_value, _locale), do: "—"

  @doc """
  A date without its year, for a place with room for a few characters: `22.07.`
  (de), `07-22` elsewhere.
  """
  def day_and_month(%Date{} = value) do
    case current_locale() do
      "de" -> Calendar.strftime(value, "%d.%m.")
      _locale -> Calendar.strftime(value, "%m-%d")
    end
  end

  @doc """
  Formats the month of a date under the locale, the month form of `date/2`:
  German reads `10.2026`, every other locale the ISO month `2026-10`. For a
  date known only to its month (a calendar fact's month timing, a per-month
  table row). Non-dates render as an em dash.
  """
  def month(value, locale \\ nil)

  def month(%Date{} = value, locale) do
    month = value.month |> Integer.to_string() |> String.pad_leading(2, "0")
    year = value.year |> Integer.to_string() |> String.pad_leading(4, "0")

    case locale || current_locale() do
      "de" -> month <> "." <> year
      _locale -> year <> "-" <> month
    end
  end

  def month(_value, _locale), do: "—"

  @doc """
  Formats an instant to the minute, in UTC, with its date under the locale:
  `04.10.2026 00:09 UTC` (de), `2026-10-04 00:09 UTC` elsewhere. For a
  compute instant a basis line names. Non-instants render as an em dash.
  """
  def utc_instant(value, locale \\ nil)

  def utc_instant(%DateTime{} = value, locale) do
    utc = DateTime.shift_zone!(value, "Etc/UTC")
    date(DateTime.to_date(utc), locale) <> " " <> Calendar.strftime(utc, "%H:%M") <> " UTC"
  end

  def utc_instant(_value, _locale), do: "—"

  @doc """
  A size in bytes as a file chooser or a journal line shows it: whole
  kilobytes below a megabyte, rounded up, one decimal above: `"103 KB"`,
  `"4,8 MB"` (de). It stays in the privacy mode, as `plain_decimal/3` does.
  """
  @spec file_size(non_neg_integer()) :: String.t()
  def file_size(bytes) when is_integer(bytes) and bytes < 1024 * 1024,
    do: "#{max(div(bytes + 1023, 1024), 1)} KB"

  def file_size(bytes) when is_integer(bytes),
    do: plain_decimal(Decimal.div(bytes, 1024 * 1024), 1) <> " MB"

  defp current_locale, do: Gettext.get_locale(PortfolixirWeb.Gettext)

  # A fraction as the one-decimal percent it is displayed as.
  defp percent_as_displayed(value), do: value |> Decimal.mult(100) |> Decimal.round(1)

  # A rounded figure that reads zero, without the negative zero a small loss
  # rounds to (`Decimal.to_string/2` prints it as "-0.00").
  defp unsigned_zero(rounded) do
    if sign(rounded) == :zero, do: Decimal.abs(rounded), else: rounded
  end

  defp sign(rounded) do
    case Decimal.compare(rounded, 0) do
      :gt -> :positive
      :lt -> :negative
      :eq -> :zero
    end
  end

  # An already rounded figure with the sign it shows: "+" for a gain, "−" for
  # a loss, none for a zero — including the negative zero a small loss rounds
  # to, which `Decimal.to_string/2` would print as "-0.00".
  defp signed_text(rounded, locale) do
    digits = rounded |> Decimal.abs() |> Decimal.to_string(:normal) |> localize(locale)

    case sign(rounded) do
      :positive -> "+" <> digits
      :negative -> @minus <> digits
      :zero -> digits
    end
  end

  defp localize(plain, locale) do
    {group, decimal} = separators(locale)
    {sign, digits} = split_sign(plain)

    {int_part, frac_part} =
      case String.split(digits, ".", parts: 2) do
        [int, frac] -> {int, frac}
        [int] -> {int, nil}
      end

    grouped = group_thousands(int_part, group)

    case frac_part do
      nil -> sign <> grouped
      frac -> sign <> grouped <> decimal <> frac
    end
  end

  defp separators("de"), do: {".", ","}
  defp separators(_locale), do: {",", "."}

  defp split_sign("-" <> rest), do: {@minus, rest}
  defp split_sign(digits), do: {"", digits}

  defp group_thousands(int_part, separator) do
    int_part
    |> String.to_charlist()
    |> Enum.reverse()
    |> Enum.chunk_every(3)
    |> Enum.map_join(separator, &List.to_string/1)
    |> String.reverse()
  end
end
