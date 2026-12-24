defmodule Portfolixir.Portfolios.BondsTest do
  # #330 (ADR-0052): the bond reading the security detail and the API serve,
  # over an invented bond — "Musterland Anleihe 2031", an ISIN with letters
  # in its national part (no real XS number carries them), invented amounts.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3, digits: 1]
  import Portfolixir.PPExport, only: [apply_beside!: 2, fixture!: 1, isin: 2, parse!: 1]

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, buy!: 3, delivery!: 6, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Bonds
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation

  @as_of ~D[2026-10-02]
  @isin "XSMUSTRL0311"

  defp bond!(attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(
          %{
            name: "Musterland Anleihe 2031",
            isin: @isin,
            currency_code: "EUR",
            asset_class: "government_bond",
            coupon_rate: "2.5",
            coupon_frequency: "annual",
            maturity_date: "2031-06-15",
            issue_date: "2021-06-15",
            face_value: "1000"
          },
          attrs
        )
      )

    security
  end

  defp dec(value), do: Decimal.new(value)

  defp assert_scale_6(actual, expected),
    do: assert(Decimal.to_string(actual, :normal) == expected)

  # User story (#330, ADR-0052 §2 and §3; board pick H3-A):
  # As the operator reading a bond held at a hundredth of its face amount,
  # I want its reading to carry the nominal I hold, the remaining term and
  # both yields from the price the valuation uses, each with its basis,
  # so that the detail and the agent read the same figures with their
  # derivation.
  #
  # Acceptance criteria:
  # - 100 units held are a nominal of 10000 in the face value's currency
  #   (the security's while none is set), and the reading states the
  #   hundredth convention.
  # - With a quote of 97.25 the yields use it: 0.025707 and 0.031718, price
  #   source quote with its date.
  # - Every metric carries a computation basis naming its input series,
  #   window, reference and gap treatment.
  # - Without a quote the yields use the last own trade price, 98.50.
  # - Nothing is named as priced on two scales.
  test "a bond held at a hundredth of its face amount reads its nominal, term and yields" do
    world = base_world()
    bond = bond!()
    buy!(world, bond, quantity: "100", price: "98.50", date: ~D[2026-03-12])

    trade_priced = Bonds.reading(bond, as_of: @as_of)
    assert trade_priced.current_yield.price.source == :trade
    assert Decimal.equal?(trade_priced.current_yield.price.value, dec("98.50"))
    assert_scale_6(trade_priced.current_yield.value, "0.025381")

    put_quote!(bond, ~D[2026-09-30], "97.25")
    reading = Bonds.reading(bond, as_of: @as_of)

    assert reading.as_of == @as_of
    assert Decimal.equal?(reading.quantity, dec("100"))
    assert Decimal.equal?(reading.nominal_held.amount, dec("10000"))
    assert reading.nominal_held.currency_code == "EUR"
    assert reading.nominal_held.computation_basis.assumptions =~ "a hundredth of the face amount"

    assert reading.remaining_term.days == 1717
    assert_scale_6(reading.current_yield.value, "0.025707")
    assert_scale_6(reading.yield_to_maturity.value, "0.031718")

    assert %{value: quote_close, date: ~D[2026-09-30], source: :quote} =
             reading.current_yield.price

    assert Decimal.equal?(quote_close, dec("97.25"))

    for metric <- [:nominal_held, :remaining_term, :current_yield, :yield_to_maturity] do
      basis = Map.fetch!(reading, metric).computation_basis

      for key <- [:input_series, :window, :reference, :gaps, :assumptions] do
        assert is_binary(Map.fetch!(basis, key)) and Map.fetch!(basis, key) != "",
               "#{metric}.computation_basis.#{key}"
      end
    end

    assert reading.yield_to_maturity.computation_basis.assumptions =~
             "(coupon + (100 − price) ÷ remaining years) ÷ price"

    assert reading.two_scales == nil
  end

  # User story (ADR-0052 §2; ADR-0004, amendment of 2026-12-03, point 1):
  # As the operator who holds a dollar bond that trades in euros and has bought
  # more of it since the day I ask about,
  # I want the nominal of that day's units in the currency the bond is
  # denominated in,
  # so that neither a later purchase nor the trading currency is read into it.
  #
  # Acceptance criteria:
  # - 100 units held on 2 October are a nominal of 10000 USD on that day; the 50
  #   bought on the 20th count from the 20th.
  # - The basis names the currency.
  test "the nominal is that of the units held on the day read, in the face value's currency" do
    world = base_world()
    bond = bond!(%{face_value_currency_code: "USD"})
    buy!(world, bond, quantity: "100", price: "98.50", date: ~D[2026-03-12])
    buy!(world, bond, quantity: "50", price: "97.25", date: ~D[2026-10-20])

    read =
      for day <- [@as_of, ~D[2026-10-19], ~D[2026-10-20]] do
        %{quantity: quantity, nominal_held: nominal} = Bonds.reading(bond, as_of: day)
        assert nominal.computation_basis.reference =~ "the face value's currency, USD"
        {day, digits(quantity), digits(nominal.amount), nominal.currency_code}
      end

    assert read == [
             {@as_of, "100", "10000", "USD"},
             {~D[2026-10-19], "100", "10000", "USD"},
             {~D[2026-10-20], "150", "15000", "USD"}
           ]
  end

  # User story (#330, the two-scales guard; bond discovery, point 5; closing
  # act on U7, finding 4; #1068, D-15, board 02 pin 4):
  # As the operator whose export may have booked a bond's nominal as its
  # quantity, or whose stored quotes sit near 1 beside bookings near 100,
  # I want that bond named as priced on two scales where its figures are
  # read, and listed among the bonds a total holds,
  # so that a value a hundred times too high or too low is visible although
  # the TTWROR hides it.
  #
  # Acceptance criteria:
  # - The finding names its direction, the latest quote and the booking it
  #   contradicts, which is a buy or a priced inbound delivery (#779); a
  #   delivery without a price is no price per unit, and without a quote there
  #   is nothing to compare.
  # - The nominal is shown as booked, not corrected.
  # - two_scales_findings/1 over a set of ids lists the same findings by name,
  #   each with its bond and its class.
  # - The rule states both bands, the bookings and the bonds it reads, and that
  #   nothing is converted.
  test "a bond whose quote and booked price are a hundredfold apart is named, with its direction" do
    world = base_world()
    day = ~D[2026-03-12]
    buy = &buy!(world, &1, quantity: &2, price: &3, date: day)
    delivery = &delivery!(world, "inbound_delivery", &1, &2, day, price: &3)

    # The booking, its units and price, the quote; the nominal as booked and
    # the direction it is named in.
    table = [
      {"bought at its face amount", buy, "10000", "0.985", "97.25", "1000000", :forward},
      {"delivered at its face amount", delivery, "10000", "0.985", "97.25", "1000000", :forward},
      {"bought near 100, quoted near 1", buy, "100", "98.40", "0.981", "10000", :reverse},
      {"delivered without a price", delivery, "10000", nil, "97.25", "1000000", nil},
      {"bought and quoted near 100", buy, "50", "99.10", "98.40", "5000", nil},
      {"never quoted", buy, "10000", "0.99", nil, "1000000", nil}
    ]

    read =
      for {name, book!, quantity, price, close, nominal, direction} <- table do
        bond = bond!(%{name: name, isin: nil})
        book!.(bond, quantity, price)
        if close, do: put_quote!(bond, ~D[2026-09-30], close)

        reading = Bonds.reading(bond, as_of: @as_of)
        assert {name, digits(reading.nominal_held.amount)} == {name, nominal}

        named =
          with %{latest_quote: quote, last_unit_scale_booking: booking} = found <-
                 reading.two_scales do
            {found.direction, found.unit_scale_bookings, quote.date, digits(quote.close),
             booking.date, digits(booking.price)}
          end

        expected =
          if direction,
            do: {direction, 1, ~D[2026-09-30], digits(dec(close)), day, digits(dec(price))}

        assert {name, named} == {name, expected}
        {bond, reading.two_scales}
      end

    listed = for {bond, found} when found != nil <- read, do: listed(bond, found)
    ids = Enum.map(read, fn {bond, _found} -> bond.id end)
    assert length(listed) == 3
    assert Bonds.two_scales_findings(ids) == Enum.sort_by(listed, & &1.name)

    [%{rule: rule} | _] = listed
    assert rule =~ "between 20 and 500 times a booked price per unit"
    assert rule =~ "a booked price per unit (a buy or a priced inbound delivery)"

    assert rule =~
             "between 1/500 and 1/20 of one, both ends included, with the quote itself at most 5"

    assert rule =~ "direction forward"
    assert rule =~ "direction reverse"
    assert rule =~ "bond or government_bond"

    assert rule =~
             "no asset class as shown (none stored, none inferred), a maturity_date or coupon_rate"

    assert rule =~ "nothing is converted"
  end

  # User story (#330, closing act on U7, finding 3):
  # As the operator's agent reading a bond whose export booked the nominal
  # as the quantity, with no quote stored yet,
  # I want the reading to refuse both yields and say why in the payload,
  # so that a ratio of a coupon to a price per unit of about 1 is never
  # read as a yield.
  #
  # Acceptance criteria:
  # - Bought 10000 at 0.984 without a quote: both yields are null with
  #   price_on_unit_scale true and the trade price they refused; the
  #   nominal held is shown as booked, 1000000.
  # - Each yield's computation basis states the rule: an own trade price of
  #   at most 5, the two-scales band's mirror.
  # - The guard stays silent: it needs a quote.
  test "a bond priced only by an own trade on the unit scale has no yield, and says why" do
    bond = bond!()
    buy!(base_world(), bond, quantity: "10000", price: "0.984", date: ~D[2026-03-12])

    reading = Bonds.reading(bond, as_of: @as_of)
    assert Decimal.equal?(reading.nominal_held.amount, dec("1000000"))

    for metric <- [:current_yield, :yield_to_maturity] do
      yield = Map.fetch!(reading, metric)

      assert yield.value == nil
      assert yield.price_on_unit_scale
      refute yield.insufficient_data
      assert yield.price.source == :trade
      assert Decimal.equal?(yield.price.value, dec("0.984"))
      assert yield.computation_basis.gaps =~ "price_on_unit_scale"
      assert yield.computation_basis.gaps =~ "at most 5"
    end

    assert reading.two_scales == nil
  end

  # User story (#330, ADR-0052 §1; #1068, D-15, board 02 pin 3; #1127):
  # As the operator whose catalog has no class for a corporate bond, because
  # the name inference recognises only government-bond names and explicit bond
  # words,
  # I want the master data I entered to bring it under the bond reading and
  # its two-scales guard, and nothing I classed or see as something else,
  # so that such a bond is not silent, while a share, a fund or a certificate
  # does not change.
  #
  # Acceptance criteria:
  # - A bond is a security of the two bond classes, stored or inferred from its
  #   name, or one shown without a class that has a maturity date or a coupon.
  # - The class as shown decides, also where it is inferred from the logo; a
  #   certificate by its name is none, although its expiry may be stored as a
  #   maturity date.
  # - Only a bond has a reading, and only a bond is listed among the findings,
  #   there with the class it is shown under.
  test "a bond is what is shown as one, or shown without a class beside a bond's master data" do
    world = base_world()
    maturity = %{maturity_date: "2033-06-30"}
    coupon = %{coupon_rate: "3"}

    # The name, the master data; the class it is shown under, whether it is
    # read as a bond. All are booked and quoted on two scales.
    table = [
      {"Classed 1", Map.put(coupon, :asset_class, "bond"), "bond", true},
      {"Classed 2", %{asset_class: "government_bond"}, "government_bond", true},
      {"Classed 3", Map.merge(maturity, %{asset_class: "etf", coupon_rate: "1"}), "etf", false},
      {"Republic of Examplia 2.25% 2035", %{}, "government_bond", true},
      {"Ostsee Hafen Anleihe", %{}, "bond", true},
      {"Ostsee Logistik 4,10% 2028/2033", maturity, nil, true},
      {"Ostsee Hafen 3% 2031", coupon, nil, true},
      {"Ostsee Holz", %{}, nil, false},
      {"Ostsee Werft", Map.merge(maturity, %{isin: "XSMUSTRL0303", logo: "/logos/ostsee.png"}),
       "equity", false},
      {"Muster Indexzertifikat", maturity, nil, false}
    ]

    read =
      for {name, attrs, class, bond?} <- table do
        {logo, attrs} = Map.pop(attrs, :logo)
        attrs = Map.merge(%{name: name, currency_code: "EUR"}, attrs)
        {:ok, security} = Catalog.create_security(Actor.owner_ui(), attrs)
        # An earlier release stored no class it had inferred.
        security = overwrite!(security, asset_class: attrs[:asset_class])

        {:ok, security} =
          if logo,
            do: Catalog.put_logo_attributes(security, %{"logo_path" => logo}),
            else: {:ok, security}

        buy!(world, security, quantity: "10000", price: "0.991", date: ~D[2026-03-12])
        put_quote!(security, ~D[2026-09-30], "99.10")
        reading = Bonds.reading(security, as_of: @as_of)

        assert {name, Security.effective_asset_class(security), Bonds.bond?(security)} ==
                 {name, class, bond?}

        assert {name, reading && reading.two_scales.direction} == {name, if(bond?, do: :forward)}
        security
      end

    assert Enum.map(
             Bonds.two_scales_findings(Enum.map(read, & &1.id)),
             &{&1.name, &1.effective_asset_class}
           ) ==
             Enum.sort(for {name, _attrs, class, true} <- table, do: {name, class})
  end

  # User story (#330, ADR-0052 §1):
  # As the operator who has entered nothing of a bond but its name,
  # I want its reading to name what is missing,
  # so that an empty figure says what would fill it.
  #
  # Acceptance criteria:
  # - Each metric names its missing inputs; the nominal of a bond not held is
  #   0, in the security's currency while no face value names another.
  test "a bond without master data, holding or price names what its figures miss" do
    {:ok, inferred} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Republic of Examplia 2.25% 2035",
        currency_code: "USD"
      })

    reading = Bonds.reading(inferred, as_of: @as_of)
    assert reading.nominal_held.currency_code == "USD"
    assert digits(reading.nominal_held.amount) == "0"
    assert reading.current_yield.missing == ["coupon_rate", "price"]
    assert reading.remaining_term.missing == ["maturity_date"]
  end

  # User story (ADR-0052 §4; ADR-0010, amendment of 2026-12-03):
  # As the operator who enters a bond's quotes by hand and bought it again
  # since the last one,
  # I want the bond's own reading to name the two scales as the list does,
  # so that opening a listed bond never shows a page that says nothing.
  #
  # Acceptance criteria:
  # - Bought at 0.985, quoted 97.25, bought again at 0.991 after the quote:
  #   the reading names two bookings on the unit scale, the last at 0.991,
  #   beside the latest stored quote, and is the finding
  #   two_scales_findings/1 lists. The reverse case reads the same way.
  # - The reading is the same from the bookings and the status a page hands
  #   in.
  # - The price of the yields stays the price on today, the newer booking.
  test "a booking newer than the latest quote leaves the reading the finding the list has" do
    world = base_world()

    for {direction, isin, first, close, second} <- [
          {:forward, "XSMUSTRL0311", "0.985", "97.25", "0.991"},
          {:reverse, "XSMUSTRL0295", "98.40", "0.981", "98.10"}
        ] do
      bond = bond!(%{name: "Musterland Anleihe #{direction}", isin: isin})
      buy!(world, bond, quantity: "100", price: first, date: ~D[2026-03-12])
      put_quote!(bond, ~D[2026-05-29], close)
      buy!(world, bond, quantity: "100", price: second, date: ~D[2026-07-01])

      reading = Bonds.reading(bond, as_of: @as_of)
      assert %{source: :trade, date: ~D[2026-07-01]} = reading.current_yield.price

      assert %{
               direction: ^direction,
               latest_quote: %{close: named_close, date: ~D[2026-05-29]},
               unit_scale_bookings: 2,
               last_unit_scale_booking: %{price: named_price, date: ~D[2026-07-01]}
             } = reading.two_scales

      assert Decimal.equal?(named_close, dec(close))
      assert Decimal.equal?(named_price, dec(second))

      assert Bonds.two_scales_findings([bond.id]) == [listed(bond, reading.two_scales)]

      handed_in = [
        as_of: @as_of,
        transactions: Ledger.list_transactions_for_security(bond.id),
        status: Valuation.security_status(bond.id)
      ]

      assert Bonds.reading(bond, handed_in) == reading
    end
  end

  # User story (#330):
  # As the operator whose Portfolio Performance export states a bond's
  # shares either as a hundredth of its face amount or as the face amount
  # itself (it has no percent quotation),
  # I want to know what the valuation, the holdings and the performance make
  # of a percent quote in each reading,
  # so that a change to how bonds are valued changes these figures on
  # purpose.
  #
  # Acceptance criteria:
  # - The bond imports as one security, classified government_bond from its
  #   name, without master data (the export carries none, ADR-0052). Its
  #   quantity is the file's shares figure, and without a quote it is valued
  #   at the buy's price, (amount - fees) / shares: right in both readings.
  # - With a percent quote stored, the quantity is multiplied by it as by a
  #   price per unit: at a hundredth of the face amount that is the bond's
  #   market value; at the face amount it is a hundred times that, in the
  #   valuation, the holdings and the performance's end value alike.
  # - The TTWROR, the deposit's growth by the coupon less the fee, is the same
  #   in both, since the first quote's step is a basis step (#545): it cannot
  #   show the error, so the two-scales guard names the bond (ADR-0052 §4).
  # - The coupon is income on the cash account, attributed to its bond
  #   (ADR-0051 I10) and to no depot.
  test "an imported bond's percent quote is multiplied by the quantity the file states" do
    for {reading, year, shares, unit_price, value, gain, total, multiple, unit_scale} <- [
          {"a hundredth of the face amount", 2035, "100.0", "98.5", "9725", "-125", "10095",
           "1.0095", nil},
          {"the face amount", 2036, "10000.0", "0.985", "972500", "962650", "972870", "97.287", 1}
        ] do
      portfolio = base_world(name: reading, cash_name: "Unused", depot_name: "Unused").portfolio
      equal = &assert_decimal(&1, &2, "#{reading}, #{&3}")

      "bond_invented.json"
      |> fixture!()
      |> String.replace("XSEXMPL20355", isin("XB", year))
      |> String.replace("2.25% 2035", "2.25% #{year}")
      |> String.replace(~s("shares": 100.0), ~s("shares": #{shares}))
      |> parse!()
      |> apply_beside!(portfolio)

      bond = Repo.get_by!(Security, isin: isin("XB", year))
      assert Security.effective_asset_class(bond) == "government_bond"
      assert %{coupon_rate: nil, maturity_date: nil, face_value: nil} = bond

      assert %{positions: [position]} = Valuation.for_portfolio(portfolio.id)
      assert position.price_source == :trade
      equal.(position.quantity, shares, "quantity")
      equal.(position.latest_price, unit_price, "price of the buy")
      equal.(position.market_value, "9850", "value at the buy's price")

      put_quote!(bond, ~D[2026-03-02], "97.25")

      assert %{positions: [position]} = valuation = Valuation.for_portfolio(portfolio.id)
      assert position.price_source == :quote
      equal.(position.market_value, value, "value at the quote")
      equal.(valuation.total_with_cash, total, "value with cash")

      assert [holding] = Ledger.holdings_for_portfolio(portfolio.id)
      equal.(holding.avg_cost, unit_price, "average cost")
      equal.(holding.cost_basis, "9850", "cost basis")
      equal.(holding.market_value, value, "the holding's value")
      equal.(holding.unrealized_pnl_abs, gain, "unrealized gain")

      assert [coupon] =
               Enum.filter(
                 Ledger.list_transactions_for_portfolio(portfolio.id),
                 &(&1.type == "interest")
               )

      assert {coupon.security_id, coupon.securities_account_id} == {bond.id, nil}
      equal.(coupon.gross_amount, "225", "coupon")

      {:ok, walk} = Performance.for_portfolio(portfolio.id, period: "max", today: ~D[2026-03-31])
      equal.(walk.end_value, total, "end value")
      equal.(walk.ttwror, "0.022", "TTWROR")
      equal.(walk.wealth_multiple, multiple, "wealth multiple")

      two_scales = Bonds.reading(bond, as_of: ~D[2026-03-31]).two_scales
      assert {reading, two_scales[:unit_scale_bookings]} == {reading, unit_scale}
    end
  end

  # A finding of the reading as the list over several bonds states it.
  defp listed(bond, finding) do
    Map.merge(finding, %{
      security_id: bond.id,
      name: bond.name,
      effective_asset_class: bond.asset_class
    })
  end
end
