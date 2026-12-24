defmodule Portfolixir.Imports.PortfolioPerformanceTest do
  use ExUnit.Case, async: true

  import Portfolixir.PPExport, only: [csv: 1, json: 1]

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview

  # User story:
  # As the operator who drops an arbitrary file on the import page,
  # I want its bytes, and its name where it has one, to tell the two export
  # formats apart,
  # so that I do not have to say which one it is.
  #
  # Acceptance criteria:
  # - A name ending in .json or .csv decides, in any case. Without one a body
  #   that starts with a brace is JSON and one with the export's CSV header
  #   is CSV; anything else is refused as an unknown format.
  describe "parse/2" do
    test "a file is read by its name's ending, else by how its body starts" do
      rows = [
        {"a JSON export", json([]), nil, :json},
        {"a JSON export after blank lines", "\n  " <> json([]), nil, :json},
        {"a CSV export", csv([]), nil, :csv},
        {"a JSON export under another ending", json([]), "export.txt", :json},
        {"neither", "hello world", nil, :unknown_format},
        {"neither, under another ending", "hello world", "export.txt", :unknown_format},
        # The parser the name chose says what the body lacks.
        {"neither, named .json", "hello world", "export.json", :invalid_json},
        {"neither, named .CSV", "hello world", "EXPORT.CSV", :missing_columns},
        {"a JSON export named .csv", json([]), "export.csv", :invalid_csv}
      ]

      wrong =
        for {row, body, filename, expected} <- rows,
            answer = read_as(body, filename),
            answer != expected,
            do: {row, answer, instead_of: expected}

      assert wrong == []
    end

    defp read_as(body, filename) do
      case PortfolioPerformance.parse(body, filename: filename) do
        {:ok, %Preview{format: format}} -> format
        {:error, {reason, _what}} -> reason
        {:error, reason} -> reason
      end
    end
  end

  # User story (#948):
  # As an operator importing an export of either format,
  # I want one check to judge a row's currencies against the catalog's list,
  # so that the two parsers can never disagree about which codes book.
  #
  # Acceptance criteria:
  # - `row_error/1` refuses a booking currency and a security currency the
  #   catalog does not list, each with its own message
  #   (`currency_message/2`, which the JSON parser also gives a currency that
  #   is not a string). An absent currency, and a listed one, pass.
  test "a currency the catalog does not list is refused by name, the booking's or the security's" do
    entry = fn currency, security_currency ->
      %Entry{
        source_row: 1,
        kind: "buy",
        quantity: Decimal.new("2"),
        currency_code: currency,
        security: %{
          name: "Example Fund",
          isin: nil,
          wkn: nil,
          ticker: nil,
          currency: security_currency
        }
      }
    end

    for {booking, security, message} <- [
          {"XEU", nil, "currency “XEU” is not supported — row not imported"},
          {"EUR", "XEU", "security currency “XEU” is not supported — row not imported"},
          {"GBX", "USD", nil},
          {nil, nil, nil}
        ],
        do: assert(PortfolioPerformance.row_error(entry.(booking, security)) == message)

    for {whose, value, message} <- [
          {:booking, 42, "currency “42” is not supported — row not imported"},
          {:security, %{"a" => 1},
           ~s(security currency “{"a":1}” is not supported — row not imported)}
        ],
        do: assert(PortfolioPerformance.currency_message(whose, value) == message)
  end

  # User story (#1118, #1193; the α closing act, UAT persona and design
  # critic; boards ux-design-2026-10-07/01-import-preview ③ and
  # ux-design-2026-10-09/07-imports ①):
  # As the operator re-dropping an export whose refused credit row was
  # imported under an older reading,
  # I want its warning to keep the refusal's figures and to say that it is
  # already imported, or where the preview lists it,
  # so that no sale is booked by hand a second time and no dividend is
  # called a sale.
  #
  # Acceptance criteria:
  # - A sale is called a sale, any other credit the booking, with a refund
  #   split off and without.
  # - The row's own message ends in the remedy; the one for a stored booking
  #   says not to book it again; the one for a booking the correction lists
  #   points to that list. The rule that refused the row is named.
  # - A debit is never refused.
  describe "a refused row's messages" do
    @again "— already imported, and it cannot be corrected here."
    @see "see “A negative tax inside a row” in the product documentation."
    @listed "— already imported; listed under “Already imported, with a different amount”."

    test "say why, that it is stored, or where it is listed" do
      sale = "Do not book the sale again; #{@see}"
      booking = "Do not enter the booking again; #{@see}"

      rows = [
        # kind, cash cell, cash, refund and rest, then how the messages start,
        # the remedy and what a stored booking says of it
        {"sell", "Gesamtpreis", "-4,90", nil, nil,
         "sell with Gesamtpreis -4,90: nothing would remain for the sale",
         "Book the sale by hand.", sale},
        {"sell", "Gesamtpreis", "10,00", "12,40", "-2,40",
         "sell with Gesamtpreis 10,00 and a tax refund of 12,40: -2,40 would remain for the sale",
         "Book the sale by hand, and the refund as a tax refund of its own.", sale},
        {"deposit", "Gesamtpreis", "0,00", nil, nil,
         "booking with Gesamtpreis 0,00: nothing would remain for the booking",
         "Enter the booking by hand.", booking},
        {"dividend", "Betrag", "1,00", "1,00", "0,00",
         "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would remain for the booking",
         "Enter the booking by hand, and the refund as a tax refund of its own.", booking}
      ]

      for {kind, cell, cash, refund, rest, refusal, remedy, stored} <- rows do
        assert {message, kept} = refused(kind, cell, cash, refund, rest)
        assert message == "#{refusal} — row not imported. #{remedy}"
        assert kept.message == "#{refusal} #{@again} #{stored}"
        assert kept.listed_message == "#{refusal} #{@listed}"
        assert kept.rule == :a5
      end

      debit = %Entry{source_row: 2, kind: "tax", gross_amount: Decimal.new("-1")}
      assert PortfolioPerformance.credit_refusal(:debit, debit, %{}) == nil
    end

    test "a delivery with a refund is named as the delivery it is, under its own rule" do
      refund = %Entry{source_row: 3, kind: "tax_refund", gross_amount: Decimal.new("0.40")}
      delivery = %Entry{source_row: 2, kind: "inbound_delivery", companion_entries: [refund]}

      assert {_message, %{rule: :a8, listed_message: listed}} =
               PortfolioPerformance.refund_refusal(delivery, "0,40")

      assert listed ==
               "inbound delivery with a tax refund of 0,40: an inbound delivery moves no cash, " <>
                 "so the refund would have no account #{@listed}"
    end

    test "say it in German" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")
      again = "— bereits importiert und hier nicht zu korrigieren."
      see = "siehe „Eine negative Steuer in einer Zeile“ in der Produktdokumentation."

      assert {_message, sale} = refused("sell", "Gesamtpreis", "-4,90", nil, nil)

      assert sale.message ==
               "Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts #{again} " <>
                 "Den Verkauf nicht noch einmal buchen; #{see}"

      assert {_message, interest} = refused("interest", "Gesamtpreis", "0,00", nil, nil)

      assert interest.message ==
               "Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts #{again} " <>
                 "Die Buchung nicht noch einmal erfassen; #{see}"
    end

    defp refused(kind, cell, cash, refund, rest) do
      entry = %Entry{source_row: 2, kind: kind, gross_amount: Decimal.new("-1")}
      written = %{cell: cell, cash: cash, refund: refund, rest: rest}
      PortfolioPerformance.credit_refusal(:credit, entry, written)
    end
  end
end
