defmodule Portfolixir.Catalog.SecurityAssetClassInferenceTest do
  # The asset class a security's name and ticker give it, read on the
  # changeset every write builds. A table row is the name (or the name and the
  # ticker) as a depot writes it and the class; every name is synthetic.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Security

  # User story (#1078, #1127):
  # As a local portfolio maintainer importing a real Portfolio Performance
  # export,
  # I want a security classed by the legal form, the instrument word or the
  # coin its name or ticker holds,
  # so that the "Unsorted" bucket holds only the truly ambiguous ones: brand
  # names without any such word.
  #
  # Acceptance criteria:
  # - A legal form, a share-class word and a depositary receipt are equity,
  #   as words of their own: "Sa…" is no "S.A.", "Transactions" no "Actions".
  # - A structured-product word keeps a name with a legal form from equity and
  #   from bond, as a word of its own too: "Computer" holds no "Put".
  #   Optionsschein and Zertifikat count inside a word, which German compounds
  #   and inflections put them in.
  # - A name that says Anleihe, Schuldverschreibung or Pfandbrief, also as the
  #   end of a compound, or Notes or Obligation(en), is a bond ahead of its
  #   issuer's legal form. "Bond", which company names use, and a bare coupon
  #   and year are not. A reverse convertible, a government bond and an ETF
  #   are decided first.
  # - A precious metal is a commodity by its exact name only, and by the name
  #   of its exchange-traded note.
  # - A fund issuer's name is a fund where no ETF word says more.
  test "a name or a ticker gives a new security its asset class" do
    wrong =
      for {name, expected} <- [
            # Legal forms and share-class words.
            {"NOVARIX Corporation", "equity"},
            {"Kittredge's Corporation", "equity"},
            {"The Brandt Holloway Company", "equity"},
            {"Kora-Vela Co.", "equity"},
            {"Global Transactions Inc", "equity"},
            {"Datenwerk Aktiengesellschaft", "equity"},
            {"Ravelli S.p.A.", "equity"},
            {"Caravella S.p.A. Azioni", "equity"},
            {"Bertelli & C. S.p.A. Azioni", "equity"},
            {"Caravella Azioni", "equity"},
            {"Skovlund A/S", "equity"},
            {"Ølstrup Aktier", "equity"},
            {"Fjordnett ASA", "equity"},
            {"Hessler KGaA", "equity"},
            {"Ventisca Acciones", "equity"},
            {"Muster Industria S.A.", "equity"},
            {"Muster Industria SA", "equity"},
            {"Muster Industrie SAS", "equity"},
            {"Muster Industrie S.A.S.", "equity"},
            {"Muster Industrie Actions", "equity"},
            {"Muster Groep Aandelen", "equity"},
            {"KERA-TEC ADV.MATER. INH.ON", "equity"},
            {"Daeyang Motor Co GDRs", "equity"},
            {"KAMSTAL GDR", "equity"},
            {"Fjellberg Gruppen Sp.ADR", "equity"},
            {"Thatcher & Bramble Canad.Depos.Receipts", "equity"},
            # The same letters inside a word, and a brand without a form.
            {"Salvento Electronics Co", nil},
            {"Sasvento Electronics Co", nil},
            {"Global Transactions Group", nil},
            {"Muster Aandelenfonds", nil},
            {"Amblewick", nil},
            # A structured-product word inside a word, then as one.
            {"Turbomatik Industrie AG", "equity"},
            {"Discovia Media Inc", "equity"},
            {"Discounthaus Muster AG", "equity"},
            {"Callwerk Telekom AG", "equity"},
            {"Muster Computer Corp", "equity"},
            {"Muster Pro.Endo AG", "equity"},
            {"Muster Totem.-u.Handelsg.mbH AG", "equity"},
            {"Muster Turbo AG", "knock_out"},
            {"Muster Bank AG O.End Examplia", "knock_out"},
            {"Société Générale TurboP 20.06.25 Examplia 40 23450", "knock_out"},
            {"DZ BANK TurboC Examplia 40 20000", "knock_out"},
            {"UniCredit TurboA 19.12.25 Examplia Tech 100", "knock_out"},
            {"Muster Call Optionsschein", "warrant"},
            {"Muster Bank AG Put Examplia", "warrant"},
            {"Muster Bank AG Disc. Examplia 2027", nil},
            {"Muster Bank AG Discount Examplia", nil},
            {"Muster Bank AG Calls Examplia", nil},
            {"Muster Bank AG Puts Examplia", nil},
            {"Muster Bank AG Optionsscheine Examplia", nil},
            {"Muster Bank AG Optionsscheinen Examplia", nil},
            {"Muster Bank AG Turbooptionsschein Examplia", nil},
            {"Muster Bank AG Indexzertifikat Examplia 50", nil},
            {"Muster Bank AG Zertifikate Examplia", nil},
            {"Muster Bank Em.-u.Handelsg.mbH AG Examplia", nil},
            {"Optionsschein Call auf Examplia", "warrant"},
            {"SG Call 15000 Examplia 40", "warrant"},
            {"HVB Turbo Long Examplia 40 O.End", "knock_out"},
            {"BNP Paribas Em.-u.Handelsg.mbH TurboL 17.01.23 Examplia Crude 58", "knock_out"},
            {"DZ BANK Faktor 4x Long", "factor_certificate"},
            {"Discount-Zertifikat auf VELMORA", "discount_certificate"},
            {"HVB DiscC VELMORA 100", "discount_certificate"},
            {"DiscP KALVO 40", "discount_certificate"},
            {"Muster Bonus-Zertifikat Examplia", "bonus_certificate"},
            {"Muster Express-Zertifikat Examplia", "express_certificate"},
            {"Northern Express Co.", "equity"},
            # Bonds, and what only looks like one.
            {"Muster Industrie AG Anleihe 2028/2033", "bond"},
            {"Muster SE Anleihe 2030", "bond"},
            {"Muster Corp 5% Notes 2031", "bond"},
            {"Muster Logistik AG Unternehmensanleihe 2029", "bond"},
            {"Muster Bank AG Inhaberschuldverschreibung 2029", "bond"},
            {"Muster Bank AG Schuldverschreibung 2030", "bond"},
            {"Muster Hypothekenbank AG Pfandbrief 2031", "bond"},
            {"Muster Hypothekenbank Hypothekenpfandbrief 2032", "bond"},
            {"Muster Kantonalbank Obligation 2030", "bond"},
            {"Muster Energie AG Obligationen 2031", "bond"},
            {"Muster Industrie AG 4,10% 2028/2033", "equity"},
            {"Muster Bond Corp", "equity"},
            {"Muster Bond 2030", nil},
            {"Muster Anleihenfonds", nil},
            {"Muster Notesbank AG", "equity"},
            {"Muster Bank AG Aktienanleihe 2027", "reverse_convertible"},
            {"Aktienanleihe auf Examplia AG", "reverse_convertible"},
            {"Bundesanleihe 2030", "government_bond"},
            {"Muster Pfandbrief UCITS ETF", "etf"},
            {"Muster Bank AG Indexzertifikat Schuldverschreibung", nil},
            # Coins, by their whole name or their ticker.
            {"Dogecoin", "crypto"},
            {"dogecoin", "crypto"},
            {"Avalanche", "crypto"},
            {"Tron", "crypto"},
            {{"Synthetic coin", "DOGE"}, "crypto"},
            {{"Synthetic coin", "AVAX"}, "crypto"},
            {{"Synthetic coin", "TRX"}, "crypto"},
            # Precious metals.
            {"Gold", "commodity"},
            {"Silber", "commodity"},
            {"Silver", "commodity"},
            {"Platin", "commodity"},
            {"Platinum", "commodity"},
            {"Boerse Stuttgart Commodities EUWAX Gold II 2017(17/Und)", "commodity"},
            {"Talmont Gold Corp", "equity"},
            # Fund issuers.
            {"AIS-AM.EXMPL EM A. EOC", "fund"},
            {"Amundi Index Examplia World", "fund"},
            {"iShares Examplia World Fund", "fund"},
            {"Xtrackers Examplia World", "fund"},
            {"Invesco Examplia Europe", "fund"},
            {"WisdomTree Examplia Europe", "fund"},
            {"iShares Core Examplia World UCITS ETF", "etf"}
          ],
          {name, ticker} = if(is_tuple(name), do: name, else: {name, nil}),
          security = write(%Security{}, %{name: name, ticker_symbol: ticker}),
          security.asset_class != expected do
        "#{name} #{ticker}: #{inspect(security.asset_class)} instead of #{inspect(expected)}"
      end

    assert wrong == [], Enum.join(wrong, "\n")
  end

  # New securities only (the Sprint 19 plan's D-5): what is stored stays the
  # operator's, whatever a later name would give.
  test "a class stored before is kept when the security is renamed" do
    security = write(%Security{}, %{name: "Muster Industrie AG 3,50% 2030"})
    assert security.asset_class == "equity"

    renamed = write(security, %{name: "Muster Industrie AG Anleihe 3,50% 2030"})
    assert renamed.asset_class == "equity"
  end

  # User story (#408, #1068):
  # As a maintainer whose securities carry friendly short names ("Amblewick")
  # without a legal form,
  # I want a resolved company logo and an ISIN together to read as equity,
  # so that the "Unassigned" bucket is not full of obvious shares, while a
  # logo or an ISIN alone decides nothing.
  #
  # Acceptance criteria:
  # - A security stored without a class is read by its name and ticker first.
  # - A class the operator set always wins.
  # - A security without a name has no class, and no structured-product word.
  test "a stored security without a class reads as its name, else its logo and ISIN, say" do
    logo = %{"logo_path" => "logos/amblewick.png"}

    for {stored, expected} <- [
          {%{name: "NOVARIX Corporation"}, "equity"},
          {%{name: "Synthetic coin", ticker_symbol: "TRX"}, "crypto"},
          {%{name: "Amblewick", isin: "USEXMPL10022", attributes: logo}, "equity"},
          {%{name: "Amblewick", isin: "USEXMPL10022"}, nil},
          {%{name: "Amblewick", isin: nil, attributes: logo}, nil},
          {%{name: "Amblewick", isin: "USEXMPL10022", attributes: logo, asset_class: "fund"},
           "fund"},
          {%{name: "Gold", isin: "USEXMPL10022", attributes: logo}, "commodity"},
          {%{name: nil}, nil}
        ] do
      assert {stored, Security.effective_asset_class(struct!(Security, stored))} ==
               {stored, expected}
    end

    refute Security.structured_product_name?(nil)
  end

  # The security a write with these fields stores.
  defp write(security, fields) do
    security
    |> Security.changeset(Map.put_new(fields, :currency_code, "EUR"))
    |> Ecto.Changeset.apply_action!(:write)
  end
end
