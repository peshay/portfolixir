defmodule Portfolixir.Catalog.Security do
  use Ecto.Schema
  import Ecto.Changeset

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.Currencies
  alias Portfolixir.Catalog.Feeds
  alias Portfolixir.Catalog.Isin
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Chains.Registry
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Input.Text
  alias Portfolixir.Lifecycle.Freeze
  alias Portfolixir.News.Alias, as: NewsAlias

  @providers ~w(portfolio_performance coingecko manual)

  # #330 (ADR-0052 §1): a bond's master data. Kept whatever the asset class,
  # read only for what `Portfolixir.Portfolios.Bonds.bond?/1` takes for a
  # bond: the two bond classes, and a security without a class that carries
  # a maturity date or a coupon rate.
  @coupon_frequencies ~w(annual semi_annual)
  @coupon_rate_column {9, 6}
  @face_value_column {20, 6}

  # A ticker's shape (#763, #888): no whitespace, no URL syntax, not made only
  # of dots, at most 64 characters. `changeset/2` and `ticker_valid?/1`
  # judge by it.
  @ticker_shape ~r/\A(?!\.+\z)[^\s\/?#%]{1,64}\z/

  @type t :: %__MODULE__{}

  schema "securities" do
    field(:name, :string)
    field(:ticker_symbol, :string)
    field(:isin, :string)
    field(:wkn, :string)
    field(:currency_code, :string)
    field(:exchange_code, :string)
    field(:asset_class, :string)
    field(:note, :string)
    field(:feed, :string)
    field(:feed_url, :string)
    field(:latest_feed, :string)
    field(:latest_feed_url, :string)
    field(:is_retired, :boolean, default: false)
    # ADR-0046 §1 (#572): a benchmark security — a price series the portfolio
    # is compared against, never offered in a booking form; it may be held.
    field(:is_benchmark, :boolean, default: false)
    # ADR-0028 §2 escape hatch: force the raw quote basis for this security's
    # provider-synced rows (providers that never back-adjust after a split).
    field(:treat_quotes_as_raw, :boolean, default: false)
    field(:online_id, :string)
    field(:provider, :string)
    field(:attributes, :map, default: %{})

    # #330 (ADR-0052 §1): the bond master data, typed columns rather than
    # keys of `attributes`. The coupon is percent of face per year (2.5, not
    # 0.025); the face value is the denomination, and under the hundredth
    # convention one unit of a holding is a hundredth of the face amount.
    field(:coupon_rate, :decimal)
    field(:coupon_frequency, :string)
    field(:maturity_date, :date)
    field(:issue_date, :date)
    field(:face_value, :decimal)
    field(:face_value_currency_code, :string)

    # ADR-0056 §2: the news identity — the SEC's CIK (10 digits) and the
    # aliases the matcher looks up — and whether the security is in the
    # news universe without a holding or a target.
    field(:news_cik, :string)
    embeds_many(:news_aliases, NewsAlias, on_replace: :delete)
    field(:news_watch, :boolean, default: false)

    # #1415 (Sprint 28 Q3): the currency the quote provider stated for the
    # security and when the sync that stored it read it, written by the quote
    # sync alone (`provider_currency_changeset/3`), never cast from a caller.
    # Null is not yet known: no sync has read one since the column exists.
    field(:provider_currency, :string)
    field(:provider_currency_at, :utc_datetime)

    # ADR-0059 §4 (Sprint 29 H1): the block chain whose halvings this
    # security is aligned on, one of `Portfolixir.Chains.Registry`'s. Set by
    # the operator or an agent through the update and never by a guess;
    # cast through the registry's known list (`cast_halving_chain/2`), so
    # an unknown name is a field error and never an atom.
    field(:halving_chain, Ecto.Enum, values: Registry.chains())

    has_many(:identifier_aliases, Portfolixir.Catalog.IdentifierAlias)

    # ADR-0044 §1 (#749): the current thesis state, a projection over the
    # security's research log, attached to the detail read by
    # `Portfolixir.Knowledge.with_thesis_state/1`. Virtual — never stored,
    # never journaled; `nil` on reads that did not compute it.
    field(:thesis_state, :map, virtual: true)

    # #330 (ADR-0052): the bond reading — nominal held, remaining term, the
    # two yields and the two-scales finding — attached to the detail read by
    # `Portfolixir.Portfolios.Bonds.with_reading/2`. Virtual, computed at
    # read; `nil` for any other security and on reads that did not compute it.
    field(:bond, :map, virtual: true)

    timestamps()
  end

  @castable ~w(
    name ticker_symbol isin wkn currency_code exchange_code asset_class
    note feed feed_url latest_feed latest_feed_url is_retired is_benchmark
    treat_quotes_as_raw online_id provider attributes coupon_rate
    coupon_frequency maturity_date issue_date face_value face_value_currency_code
    news_cik news_watch
  )a

  @logo_keys ~w(logo_path logo_source logo_source_host logo_locked logo_file_missing)

  @doc """
  The logo bookkeeping (`logo_path`, `logo_source`, `logo_locked`, since
  #933 `logo_file_missing`, the reconciliation's mark for a path that names no
  file, and since H61 `logo_source_host`, the host a manual override's URL
  named) is written only by `Portfolixir.Catalog.LogoStore` and the
  reconciliation through this changeset (#766). A nil value removes the key.
  Every other attribute is left untouched.
  """
  def logo_changeset(security, logo_attrs) when is_map(logo_attrs) do
    existing = security.attributes || %{}
    logo = Map.take(logo_attrs, @logo_keys)

    merged =
      existing
      |> Map.merge(logo)
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)
      |> Map.new()

    change(security, attributes: merged)
  end

  # Three ASCII letters, as written: an ISO 4217 code, or one of the
  # minor-unit codes Yahoo states (GBp, ZAc, ILA).
  @provider_currency_shape ~r/\A[A-Za-z]{3}\z/

  @doc """
  Whether `value` has the shape `provider_currency_changeset/3` stores: three
  ASCII letters, as written. The quote adapters refuse a stated currency
  of any other shape before they compare it (closing act, QA3).
  """
  @spec provider_currency_shape?(String.t()) :: boolean()
  def provider_currency_shape?(value) when is_binary(value),
    do: value =~ @provider_currency_shape

  @doc """
  The quote sync's record of the currency its provider stated (#1415):
  `provider_currency` and `provider_currency_at`, nothing else. The value is
  the provider's, so it is bounded here as any foreign text is: three
  letters, kept as written (`GBp` is not `GBP`), or a field error and no
  write. A currency equal to the stored one changes nothing, so the time
  stays that of the read that stored it.
  """
  def provider_currency_changeset(security, currency, %DateTime{} = read_at) do
    if security.provider_currency == currency do
      change(security)
    else
      security
      |> change(
        provider_currency: currency,
        provider_currency_at: DateTime.truncate(read_at, :second)
      )
      |> Text.validate(:provider_currency, max: 3)
      |> validate_format(:provider_currency, @provider_currency_shape)
    end
  end

  def changeset(security, attrs) do
    security
    |> cast(attrs, @castable)
    |> cast_halving_chain(attrs)
    # The caller's attributes meet the text rule at any depth before they are
    # merged (E25 S4, G24): the database refuses a NUL in a jsonb key or
    # value, which would otherwise be a failed write.
    |> Text.validate_map(:attributes)
    |> protect_attributes()
    # The registry's whole-number attributes are typed at write (H37): a
    # number or its text is stored as a number, anything else is a field
    # error, so a numeric sort never meets a word.
    |> type_whole_number_attributes()
    # The map as it will be stored, merged with what is there, is bounded
    # (E25 S6, G02): a writer adding keys on every call cannot grow the row,
    # and each journal entry of it, without end.
    |> Text.validate_map_size(:attributes, max_bytes: Text.attributes_max_bytes())
    |> check_constraint(:attributes, name: :securities_attributes_length_check)
    # E25 S5 (G23): a name is stored without the format characters that
    # render as nothing, so no two names differ only by what cannot be seen.
    |> normalize_text(:name, &Text.strip_format_characters/1)
    |> normalize_text(:ticker_symbol, &String.upcase/1)
    |> normalize_text(:currency_code, &String.upcase/1)
    |> normalize_text(:exchange_code, &String.upcase/1)
    |> normalize_text(:wkn, &String.upcase/1)
    |> normalize_text(:isin, &String.upcase/1)
    |> normalize_text(:face_value_currency_code, &String.upcase/1)
    |> empty_to_nil([
      :ticker_symbol,
      :isin,
      :wkn,
      :exchange_code,
      :asset_class,
      :note,
      :feed,
      :feed_url,
      :latest_feed,
      :latest_feed_url,
      :online_id,
      :provider,
      :coupon_frequency,
      :face_value_currency_code
    ])
    |> default_attributes()
    |> infer_asset_class()
    |> validate_required([:name, :currency_code])
    # The width of the columns they are stored in (E25 S3, F29), counted in
    # code points, and no character the database refuses (E25 S4, G17, G24):
    # an over-long or garbled name, identifier or quote-feed URL, typed,
    # imported or taken from a search provider, is a field error rather than a
    # failed write. After L1's identity freeze, which stays as it is.
    |> Text.validate(
      [
        :name,
        :ticker_symbol,
        :isin,
        :wkn,
        :exchange_code,
        :feed_url,
        :latest_feed_url,
        :online_id,
        :news_cik
      ],
      max: 255
    )
    |> Text.validate(:note, multiline: true, max: Text.free_text_max())
    |> check_constraint(:note, name: :securities_note_length_check)
    # A ticker and a provider id travel in provider request paths (#763, F31):
    # no whitespace, no URL syntax, not made only of dots (a relative-path
    # segment), bounded length. Real shapes (BRK-B, ^GDAXI, EURUSD=X, 0005.HK,
    # an ISIN, a CoinGecko coin id) pass.
    |> validate_format(:ticker_symbol, @ticker_shape, message: "is not a ticker symbol")
    |> validate_format(:online_id, ~r/\A(?!\.+\z)[^\s\/?#%]{1,128}\z/,
      message: "is not a provider id"
    )
    |> validate_changed_identifiers()
    |> validate_length(:currency_code, is: 3)
    |> validate_inclusion(:currency_code, Currencies.codes(), message: "is invalid")
    |> validate_inclusion(:asset_class, AssetClasses.codes(), message: "is invalid")
    |> validate_inclusion(:provider, @providers, message: "is invalid")
    |> validate_feed(:feed)
    |> validate_feed(:latest_feed)
    |> validate_bond_terms()
    |> validate_news_identity()
    |> unique_constraint([:provider, :online_id],
      name: :securities_provider_online_id_unique_index
    )
    |> unique_constraint(:isin, name: :securities_isin_unique_index)
    |> check_constraint(:halving_chain, name: :securities_halving_chain_check)
    # ADR-0050 §11: `currency_code` freezes once the security has a
    # transaction or a quote — whichever writer built this changeset (a form,
    # the API, a search result merged into an existing security).
    |> Freeze.validate()
  end

  # ADR-0059 §4: a registered chain's name or atom, or nil to unbind; any
  # other value is refused on the field. The name is mapped through the
  # registry's known list, so input never becomes an atom.
  defp cast_halving_chain(changeset, attrs) do
    case fetch_attr(attrs, :halving_chain) do
      :absent ->
        changeset

      {:ok, value} when value in [nil, ""] ->
        put_change(changeset, :halving_chain, nil)

      {:ok, value} ->
        case Registry.fetch(value) do
          {:ok, chain} -> put_change(changeset, :halving_chain, chain)
          :error -> add_error(changeset, :halving_chain, "is not a registered chain")
        end
    end
  end

  defp fetch_attr(attrs, field) do
    cond do
      Map.has_key?(attrs, field) -> {:ok, Map.get(attrs, field)}
      Map.has_key?(attrs, Atom.to_string(field)) -> {:ok, Map.get(attrs, Atom.to_string(field))}
      true -> :absent
    end
  end

  # E25 S5 (G23): an identifier CHANGED on a stored security meets the
  # catalog's rules, so a lookalike can never replace the identifier the
  # exports carry: the ISIN predicate with its check digit, a WKN of six
  # letters or digits, a ticker of printable ASCII. A value resent unchanged
  # is no change, and a new security keeps what it is created with (its
  # identifiers come from providers and exports, and an import checks its
  # ISINs at parse).
  @wkn_shape ~r/\A[A-Z0-9]{6}\z/
  @printable_ascii ~r/\A[\x21-\x7E]+\z/

  @doc """
  Whether `value` is a ticker the catalog stores on a new security: the shape
  `changeset/2` judges an upper-cased ticker by (#763, #888), for a writer
  that decides before it writes (an import that drops an unusable ticker
  instead of failing the file, security review 2026-10-12, H57).
  """
  @spec ticker_valid?(term()) :: boolean()
  def ticker_valid?(value) when is_binary(value),
    do: Regex.match?(@ticker_shape, String.upcase(value))

  def ticker_valid?(_value), do: false

  @doc """
  Whether `value` meets the rule a changed `field` (`:isin`, `:wkn` or
  `:ticker_symbol`) must meet on a stored security (E25 S5, G23) — the rule
  `changeset/2` applies, for a writer that decides before it writes (the
  security merge's adoption, ADR-0050 §9).
  """
  @spec identifier_valid?(:isin | :wkn | :ticker_symbol, term()) :: boolean()
  def identifier_valid?(:isin, value), do: Isin.valid?(value)
  def identifier_valid?(:wkn, value), do: is_binary(value) and Regex.match?(@wkn_shape, value)

  def identifier_valid?(:ticker_symbol, value),
    do: is_binary(value) and Regex.match?(@printable_ascii, value)

  defp validate_changed_identifiers(%Ecto.Changeset{data: data} = changeset) do
    if Ecto.get_meta(data, :state) == :loaded do
      changeset
      |> validate_change(:isin, fn :isin, isin ->
        if Isin.valid?(isin),
          do: [],
          else: [
            isin:
              {"is not an ISIN (two letters, nine letters or digits and a check digit)",
               validation: :isin}
          ]
      end)
      |> validate_format(:wkn, @wkn_shape, message: "is not a WKN (six letters or digits)")
      |> validate_format(:ticker_symbol, @printable_ascii,
        message: "must be printable ASCII characters"
      )
    else
      changeset
    end
  end

  # The delete changeset lives with the hardened delete path
  # (`Portfolixir.Lifecycle.Delete.delete_changeset/1`, ADR-0050 §11): it
  # declares every foreign key onto `securities` from the disposition map, so
  # a reference added later — research notes (ADR-0044 §3), events
  # (ADR-0048), rule versions (ADR-0049 §8) — is a 409, never a 500.

  def asset_classes, do: AssetClasses.codes()
  def providers, do: @providers

  @doc "The coupon payment frequencies a bond's master data may name (ADR-0052 §1)."
  def coupon_frequencies, do: @coupon_frequencies

  # ADR-0056 §2: the CIK as its 10 digits, zero-padded; each alias checked by
  # `Portfolixir.News.Alias`; at most 50, no token twice.
  @cik_shape ~r/\A[0-9]{1,10}\z/

  defp validate_news_identity(changeset) do
    changeset
    |> update_change(:news_cik, &normalize_cik/1)
    |> validate_change(:news_cik, fn :news_cik, cik ->
      if Regex.match?(~r/\A[0-9]{10}\z/, cik),
        do: [],
        else: [news_cik: "is not a CIK (1 to 10 digits)"]
    end)
    |> validate_required([:news_watch])
    |> cast_embed(:news_aliases, with: &NewsAlias.changeset/2)
    |> validate_length(:news_aliases, max: NewsAlias.max_aliases())
    |> validate_distinct_tokens()
    |> check_constraint(:news_cik, name: :securities_news_cik_check)
    |> check_constraint(:news_aliases, name: :securities_news_aliases_check)
  end

  defp normalize_cik(cik) when is_binary(cik) do
    cik = String.trim(cik)

    cond do
      cik == "" -> nil
      Regex.match?(@cik_shape, cik) -> String.pad_leading(cik, 10, "0")
      true -> cik
    end
  end

  defp normalize_cik(cik), do: cik

  defp validate_distinct_tokens(changeset) do
    tokens =
      changeset
      |> get_field(:news_aliases, [])
      |> Enum.map(& &1.token)
      |> Enum.reject(&is_nil/1)

    case tokens -- Enum.uniq(tokens) do
      [] ->
        changeset

      [twice | _] ->
        add_error(changeset, :news_aliases, "lists the token \"%{token}\" twice", token: twice)
    end
  end

  # #330 (ADR-0052 §1): each value a bond can carry, refused on its own field.
  # Nothing is required: a cell whose input is missing says so on the screen.
  defp validate_bond_terms(changeset) do
    changeset
    |> BoundedDecimal.bound_to_column(:coupon_rate, @coupon_rate_column)
    |> validate_number(:coupon_rate, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> BoundedDecimal.bound_to_column(:face_value, @face_value_column)
    |> validate_number(:face_value, greater_than: 0)
    |> validate_inclusion(:coupon_frequency, @coupon_frequencies, message: "is invalid")
    |> validate_inclusion(:face_value_currency_code, Currencies.codes(), message: "is invalid")
    |> BoundedDate.validate([:maturity_date, :issue_date])
    |> validate_maturity_after_issue()
  end

  defp validate_maturity_after_issue(changeset) do
    issue_date = get_field(changeset, :issue_date)
    maturity_date = get_field(changeset, :maturity_date)

    if match?(%Date{}, issue_date) and match?(%Date{}, maturity_date) and
         Date.compare(maturity_date, issue_date) != :gt do
      add_error(changeset, :maturity_date, "must be after the issue date")
    else
      changeset
    end
  end

  def effective_asset_class(%__MODULE__{asset_class: asset_class}) when is_binary(asset_class),
    do: asset_class

  def effective_asset_class(%__MODULE__{} = security) do
    infer_asset_class_code(security.name, security.isin, security.ticker_symbol) ||
      inferred_from_logo(security)
  end

  def effective_asset_class(_), do: nil

  # A name-unresolved instrument that has an ISIN *and* a resolved company logo
  # is treated as equity: the logo pipeline already decided "this is a company",
  # and the ISIN marks it as a real listed instrument (not a bare crypto or
  # commodity). ISIN structure alone is not a reliable asset-class signal, so it
  # is only used together with the company-logo result (#408). A user-set class
  # always wins (handled by the binary-asset_class clause above).
  defp inferred_from_logo(%__MODULE__{isin: isin, attributes: attributes})
       when is_binary(isin) and isin != "" do
    if is_binary(get_in(attributes || %{}, ["logo_path"])), do: "equity"
  end

  defp inferred_from_logo(_security), do: nil

  defp validate_feed(changeset, field) do
    case get_field(changeset, field) do
      nil ->
        changeset

      "" ->
        changeset

      value ->
        if Feeds.supported?(value), do: changeset, else: add_error(changeset, field, "is invalid")
    end
  end

  defp default_attributes(changeset) do
    update_change(changeset, :attributes, fn
      nil -> %{}
      value when is_map(value) -> value
      _ -> %{}
    end)
  end

  defp infer_asset_class(changeset) do
    case get_field(changeset, :asset_class) do
      nil ->
        class =
          changeset
          |> get_field(:name)
          |> infer_asset_class_code(
            get_field(changeset, :isin),
            get_field(changeset, :ticker_symbol)
          )

        if class, do: put_change(changeset, :asset_class, class), else: changeset

      _asset_class ->
        changeset
    end
  end

  # Decided against a default "ISIN + ticker present → equity" rule:
  # funds without "ETF" in their name (e.g. "AIS-AM.MSCI EM A. EOC") share the
  # same ISIN+ticker structure as equities and are a frequent false-positive.
  # The fund_or_nil/1 fallback handles these without overfitting.
  defp infer_asset_class_code(name, _isin, ticker_symbol) do
    cond do
      government_bond_name?(name) -> "government_bond"
      etf_name?(name) -> "etf"
      crypto_name?(name) or crypto_ticker?(ticker_symbol) -> "crypto"
      commodity_name?(name) -> "commodity"
      # Certificate/leverage products are checked before equities because their
      # names often also carry an issuer suffix (e.g. "Aktienanleihe … AG"),
      # and so are the explicit bond words (#1127), for the same reason.
      true -> derivative_class(name) || bond_or_nil(name) || company_class(name)
    end
  end

  defp company_class(name), do: equity_or_nil(name) || fund_or_nil(name)

  # #1127 (the Sprint 20 plan's D-4): a name that says it is a bond is one,
  # whatever legal form its issuer carries. Anleihe, Schuldverschreibung and
  # Pfandbrief also end a German compound (Unternehmensanleihe,
  # Inhaberschuldverschreibung, Hypothekenpfandbrief), whose last part names
  # the thing, so "Anleihenfonds" is no bond; Notes and Obligation(en) are
  # words. "Bond" is not one of them, because company names use it, and
  # neither is a bare coupon-and-year pattern ("4,10% 2028"), which shares
  # and funds carry too. The rules before this one still decide first
  # ("Aktienanleihe" is a reverse convertible, "Bundesanleihe" a government
  # bond, an ETF token an etf), and a structured-product word keeps a name
  # from bond as it does from equity: a certificate is legally a
  # Schuldverschreibung as well.
  defp bond_or_nil(name) do
    if bond_name?(name) and not structured_product_name?(name), do: "bond", else: nil
  end

  defp bond_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/(anleihe|schuldverschreibung|pfandbrief)\b|\bNotes\b|\bObligation(?:en)?\b/iu,
      name
    )
  end

  defp bond_name?(_), do: false

  # Physically-backed precious-metal products (e.g. EUWAX/Xetra Gold) and
  # bare precious-metal holdings (e.g. a "Gold" position on bitcoin.de). The
  # bare-name branch is exact-match only so "Barrick Gold Corp" stays equity.
  defp commodity_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/EUWAX\s*Gold|Xetra[\s-]?Gold|Physical\s+(Gold|Silver|Platinum|Palladium)|\bGold\s+Bullion\b|^(Gold|Silber|Silver|Platin(?:um)?)$/i,
      name
    )
  end

  defp commodity_name?(_), do: false

  defp equity_or_nil(name) do
    if equity_name?(name) and not structured_product_name?(name), do: "equity", else: nil
  end

  defp fund_or_nil(name) do
    if fund_name?(name), do: "fund", else: nil
  end

  # Conservative mapping of structured/leverage products (DDV taxonomy) to a leaf
  # asset-class code. Only matches derivative-specific tokens so ordinary equities
  # (e.g. "American Express") are never misread as certificates.
  defp derivative_class(name) when is_binary(name) do
    cond do
      knockout_name?(name) -> "knock_out"
      Regex.match?(~r/\bDisc[CP]|Discount[\s-]?(Zertifikat|Cap)/i, name) -> "discount_certificate"
      Regex.match?(~r/\bOptionsschein\b|\bWarrant\b/i, name) -> "warrant"
      Regex.match?(~r/\bFaktor\b/i, name) -> "factor_certificate"
      Regex.match?(~r/Aktienanleihe|Reverse[\s-]?Convertible/i, name) -> "reverse_convertible"
      Regex.match?(~r/Bonus[\s-]?(Zertifikat|Cap)/i, name) -> "bonus_certificate"
      Regex.match?(~r/Express[\s-]?Zertifikat/i, name) -> "express_certificate"
      # Bare Call/Put is broker shorthand for a warrant; checked last so e.g.
      # "Turbo Call" is a knock-out and "DiscC" a discount certificate.
      Regex.match?(~r/\b(Call|Put)\b/i, name) -> "warrant"
      true -> nil
    end
  end

  defp derivative_class(_), do: nil

  defp knockout_name?(name) do
    Regex.match?(
      ~r/\bTurbo[A-Z]?\b|Knock[\s-]?Out|\bKO\b|Mini[\s-]?Future|\bO\.End\b|Open[\s-]?End[\s-]?Turbo|\bWAVE\b|Unlimited\s+Turbo/i,
      name
    )
  end

  defp government_bond_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/(bundesrepublik|bundesanleihe|bundesobligation|bundesschatz|staatsanleihe|treasury\s+(note|bond|bill)|government\s+bond|sovereign\s+bond|republic\s+of|kingdom\s+of|^anleihe\s+(australien|belgien|deutschland|frankreich|italien|kanada|niederlande|norwegen|österreich|singapur|spanien|usa|vereinigte\s+staaten|united\s+states)\b)/i,
      name
    )
  end

  defp government_bond_name?(_), do: false

  defp etf_name?(name) when is_binary(name) do
    Regex.match?(~r/\b(U\.?ETF|UETF|UCITS\s+ETF|ETF|ETC|ETN|ETP)\b/i, name)
  end

  defp etf_name?(_), do: false

  defp crypto_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/^\s*(bitcoin|ethereum|ether|solana|cardano|polkadot|litecoin|chainlink|ripple|xrp|dogecoin|avalanche|tron)\s*$/i,
      name
    )
  end

  defp crypto_name?(_), do: false

  defp crypto_ticker?(ticker) when is_binary(ticker) do
    Regex.match?(~r/^(BTC|ETH|SOL|ADA|DOT|LTC|LINK|XRP|DOGE|AVAX|TRX)([-.][A-Z]{3})?$/i, ticker)
  end

  defp crypto_ticker?(_), do: false

  @doc """
  Whether `name` carries a structured-product word (Turbo, Disc, Discount,
  Call, Put, Optionsschein, Zertifikat, O.End, Em.-u.Handelsg.mbH): the
  exclusion that keeps a certificate whose name also carries its issuer's
  legal form from reading as equity. `Portfolixir.Portfolios.Bonds` reads it
  too, so a certificate whose expiry is stored as a maturity date is not
  read as a bond (#1068).
  """
  @spec structured_product_name?(term()) :: boolean()
  # #1078: the short words are anchored at word boundaries, so "put" in
  # "Computer" or "disc" in a brand no longer keeps a company from equity;
  # the plurals Calls and Puts are words too. Optionsschein and Zertifikat
  # stay substrings, as before: German compounds and inflections carry them
  # inside a word ("Indexzertifikat", "Optionsscheine"), and no company name
  # does.
  def structured_product_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/\bTurbo[A-Z]?\b|\bDisc[CP]?\b|\bDiscount\b|\bCalls?\b|\bPuts?\b|Optionsschein|Zertifikat|\bO\.End\b|\bEm\.-u\.Handelsg\.mbH/i,
      name
    )
  end

  def structured_product_name?(_name), do: false

  # #1078: "Actions", "Aandelen", "S.A." / "SA" and "S.A.S." / "SAS" are
  # whole words, so "Transactions", an "Aandelenfonds" or a brand starting
  # with "Sa" is no legal form.
  defp equity_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/(Registered\s+Shares?|Registered\s+Part\.?\s*Shares?|Reg\.?\s*Shares?|Inhaber-Aktien|Namens-Aktien|Vorzugsaktien|\bActions\b|\bAandelen\b|Common\s+Stock|\bInc\.?\b|\bCorp\.?\b|\bCorporation\b|\bCompany\b|\bCo\.|\bLtd\.?\b|\bAG\b|\bSE\b|\bPLC\b|S\.p\.A\.|\bS\.?A\b\.?|\bS\.?A\.?S\b\.?|SA\/NV|\bAktiengesellschaft\b|\bA\/S\b|\bASA\b|\bKGaA\b|\bAzioni\b|\bAcciones\b|\bAktier\b|\b(?:Sp\.)?ADR(?:s)?\b|\bGDR(?:s)?\b|Depos\.?\s*Receipts?|\bINH\.ON\b)/i,
      name
    )
  end

  defp equity_name?(_), do: false

  # Known fund-issuer prefixes (kept in sync with LogoLookup's issuer list).
  # Only reached when no ETF token and no equity suffix was found, so false
  # positives for pure bank equities (UBS AG, BNP Paribas SA) are filtered
  # out by equity_or_nil first.
  defp fund_name?(name) when is_binary(name) do
    Regex.match?(
      ~r/\biShares\b|\bVanguard\b|\bLyxor\b|\b(?:AIS-?AM|Amundi)\b|\bXtrackers\b|\bSPDR\b|\bInvesco\b|\bWisdomTree\b|\bVanEck\b|\bFidelity\b|\bDeka\b/i,
      name
    )
  end

  defp fund_name?(_), do: false

  # An attributes update merges into the stored map rather than replacing it,
  # a nil value removes a key, and the logo bookkeeping is never taken from
  # the caller: the incoming logo keys are dropped and the stored ones kept
  # (#766). Only `logo_changeset/2` writes them.
  defp protect_attributes(changeset) do
    case fetch_change(changeset, :attributes) do
      # A nil replaces nothing either: the logo keys survive it (#766).
      {:ok, nil} ->
        protect_attributes(put_change(changeset, :attributes, %{}))

      {:ok, incoming} when is_map(incoming) ->
        existing = changeset.data.attributes || %{}

        merged =
          existing
          |> Map.merge(Map.drop(incoming, @logo_keys))
          |> Enum.reject(fn {_key, value} -> is_nil(value) end)
          |> Map.new()
          |> Map.merge(Map.take(existing, @logo_keys))

        put_change(changeset, :attributes, merged)

      _no_change ->
        changeset
    end
  end

  defp type_whole_number_attributes(changeset) do
    case fetch_change(changeset, :attributes) do
      {:ok, attributes} when is_map(attributes) ->
        existing = changeset.data.attributes || %{}

        Enum.reduce(SecurityFields.whole_number_attribute_keys(), changeset, fn key, acc ->
          type_whole_number(acc, key, Map.get(attributes, key), Map.get(existing, key))
        end)

      _no_change ->
        changeset
    end
  end

  # A value stored before the rule and left as it is stays (the sort reads it
  # as empty); only what this write brings is typed.
  defp type_whole_number(changeset, _key, nil, _existing), do: changeset
  defp type_whole_number(changeset, _key, same, same), do: changeset

  defp type_whole_number(changeset, key, value, _existing) do
    case SecurityFields.whole_number(value) do
      {:ok, number} ->
        update_change(changeset, :attributes, &Map.put(&1, key, number))

      :error ->
        add_error(changeset, :attributes, "%{key} must be a whole number",
          key: key,
          validation: :whole_number
        )
    end
  end

  defp normalize_text(changeset, field, fun) do
    update_change(changeset, field, fn
      value when is_binary(value) -> value |> String.trim() |> fun.()
      value -> value
    end)
  end

  defp empty_to_nil(changeset, fields) do
    Enum.reduce(fields, changeset, fn field, acc ->
      update_change(acc, field, fn
        value when is_binary(value) ->
          value = String.trim(value)
          if value == "", do: nil, else: value

        value ->
          value
      end)
    end)
  end
end
