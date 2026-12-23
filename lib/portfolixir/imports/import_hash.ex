defmodule Portfolixir.Imports.ImportHash do
  @moduledoc """
  The content hash of an import row (#533, ADR-0029, ADR-0050 §3): the
  re-import contract's first check, computed from file-side fields plus the
  portfolio before anything resolves.

  The fields are the row's kind, date and time, its security (ISIN, else
  name), quantity, price, amount, fees and taxes, its four Portfolio
  Performance account and depot names, and the portfolio id.

  **The amount is the file's, not the booked cash** (ADR-0053 §3). For a
  Portfolio Performance CSV row it is the row's Betrag, PP's gross value,
  even where the row books its Gesamtpreis: the hash read the Betrag before
  ADR-0053 made the row book the Gesamtpreis, so every hash stored before
  stays byte-identical, and a re-drop of a file imported under the old
  reading is all hash hits. For a JSON row it is the `amount`, which is also
  its booked cash unless a tax refund is split off it (ADR-0053 A1: the row
  then books the `amount` less the refund on a credit, plus it on a debit).
  The parsers carry it as the entry's `hash_amount`; an
  entry without one (a split-off refund, an entry built by hand) is hashed
  over its `gross_amount`.

  **The price is the file's too** (ADR-0053 A3, the amendment of
  2026-10-07). A JSON purchase or sale with a negative tax unit carries the
  price derived the way it was before that amendment as its `hash_price`,
  and the hash reads it in place of the booked `price`, so the hash of every
  such row stays byte-identical. An entry without one (every other row, a CSV
  row whose price is its Kurs) is hashed over its `price`.

  A tax refund the parser splits off a row (a companion) is hashed with its
  row, `companion/4` (E25 S5, F37), and the applier checks it by that hash
  and the one this module gave it before as a row of its own.

  **Injective, and every stored hash stays valid** (E25 S5, F36; risk-tier:
  idempotency, ADR-0036). Up to Sprint 15 the fields were joined with `|`
  and hashed, so two rows whose fields joined to one string (a separator
  moved from one name into its neighbour) shared one hash, and the second
  was skipped as already imported. Now:

    * a row with no `|` in any field hashes exactly as before — such a join
      has exactly one reading, so it is injective, and every hash stored for
      such a row stays valid;
    * a row with `|` in a field is hashed over its length-prefixed fields
      behind a leading NUL byte, which no joined form begins with, so it can
      share a hash with no other row. `legacy/2` names the hash the joined
      formula gave it, for the applier to recognise a row stored before this
      change.

  **The security's name is the one the parser read.** A JSON row naming
  "V + S AG" and no ISIN used to hash the joined "V+SAG" the parser made of
  it; it hashes the name as written now, as a CSV row of the same booking
  does. A name with a space between every character is still joined by the
  JSON parser and hashed joined, while a CSV row hashes it as written.
  `identifying/2` and `identifying_companion/4` name every hash a stored
  booking of a row may hold, the ones over the joined name
  (`SecurityName.joined/1`) and over the name as the file writes it (the
  entry's `written_name`) among them, so a row stored under either is still
  recognised, from either format.

  The legacy hash of a separator-bearing row is ambiguous by construction:
  a different row whose fields joined to the same string would be taken for
  the stored one. That is the closed direction for idempotency (nothing books
  twice), it only matches rows stored before this change, and the applier
  lists such a row among those already booked.
  """

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.SecurityName

  @separator "|"

  @doc "The content hash of `entry` imported into `portfolio_id`."
  @spec compute(Entry.t(), integer()) :: String.t()
  def compute(%Entry{} = entry, portfolio_id) when is_integer(portfolio_id) do
    parts = parts(entry, portfolio_id)

    if separator_bearing?(parts),
      do: digest(["\0" | length_prefixed(parts)]),
      else: joined(parts)
  end

  @doc """
  The content hash of the `index`-th companion `entry` split off the row
  whose hash is `parent_hash` (E25 S5, F37): the parent's hash, the
  companion's position and the companion's own hash, length-prefixed behind
  a leading byte no other form begins with. Two equal refunds split off two
  different rows hash apart; the same file hashes the same.
  """
  @spec companion(String.t(), pos_integer(), Entry.t(), integer()) :: String.t()
  def companion(parent_hash, index, %Entry{} = entry, portfolio_id)
      when is_binary(parent_hash) and is_integer(index) and is_integer(portfolio_id) do
    digest([
      "\x01"
      | length_prefixed([parent_hash, Integer.to_string(index), compute(entry, portfolio_id)])
    ])
  end

  @doc """
  The hash the Sprint 15 formula gave `entry` when it differs from
  `compute/2` — the row carries the separator in a field — or `nil`.
  """
  @spec legacy(Entry.t(), integer()) :: String.t() | nil
  def legacy(%Entry{} = entry, portfolio_id) when is_integer(portfolio_id) do
    parts = parts(entry, portfolio_id)
    if separator_bearing?(parts), do: joined(parts)
  end

  @doc """
  Every hash that identifies a stored booking of the row `entry`, its own
  (`compute/2`) first: with it the one the Sprint 15 formula gave it
  (`legacy/2`), and both over the joined form of its security's name and over
  that name as the file writes it.
  """
  @spec identifying(Entry.t(), integer()) :: nonempty_list(String.t())
  def identifying(%Entry{} = entry, portfolio_id) when is_integer(portfolio_id) do
    entry
    |> name_readings()
    |> Enum.flat_map(&[compute(&1, portfolio_id), legacy(&1, portfolio_id)])
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  @doc """
  Every hash that identifies a stored booking of the `index`-th companion
  `entry` split off the row `parent`, its own (`companion/4`) first: with it
  the ones over the joined form of the security's name and over that name as
  the file writes it, and the hashes it carried as a row of its own
  (`identifying/2`; a standalone refund row with the same fields holds those
  too — the closed direction, as for the legacy hash).
  """
  @spec identifying_companion(Entry.t(), pos_integer(), Entry.t(), integer()) ::
          nonempty_list(String.t())
  def identifying_companion(%Entry{} = parent, index, %Entry{} = entry, portfolio_id)
      when is_integer(index) and is_integer(portfolio_id) do
    # A companion carries its parent's security and its written name, so the
    # readings pair up.
    with_parent =
      Enum.zip_with(name_readings(parent), name_readings(entry), fn parent, entry ->
        parent |> compute(portfolio_id) |> companion(index, entry, portfolio_id)
      end)

    Enum.uniq(with_parent ++ identifying(entry, portfolio_id))
  end

  # The entry as the parser read its security's name, then with the joined
  # form of that name, then with the name as the file writes it, each where
  # it differs.
  defp name_readings(%Entry{security: %{name: name} = security} = entry) when is_binary(name) do
    [name, SecurityName.joined(name), entry.written_name || name]
    |> Enum.uniq()
    |> Enum.map(&%{entry | security: %{security | name: &1}})
  end

  defp name_readings(%Entry{} = entry), do: [entry]

  defp parts(%Entry{} = entry, portfolio_id) do
    [
      entry.kind,
      date_str(entry.date),
      time_str(entry.time),
      security_key(entry.security),
      decimal_str(entry.quantity),
      decimal_str(hash_price(entry)),
      decimal_str(hash_amount(entry)),
      decimal_str(entry.fees),
      decimal_str(entry.taxes),
      entry.pp_portfolio_name || "",
      entry.pp_account_name || "",
      entry.pp_counter_portfolio_name || "",
      entry.pp_counter_account_name || "",
      Integer.to_string(portfolio_id)
    ]
  end

  # ADR-0053 §3: the file's amount, never the cash a CSV row now books.
  defp hash_amount(%Entry{hash_amount: nil, gross_amount: gross_amount}), do: gross_amount
  defp hash_amount(%Entry{hash_amount: hash_amount}), do: hash_amount

  # ADR-0053 A3: the price a JSON trade with a negative tax unit was hashed
  # with before the amendment of 2026-10-07, never the price it now books.
  defp hash_price(%Entry{hash_price: nil, price: price}), do: price
  defp hash_price(%Entry{hash_price: hash_price}), do: hash_price

  defp separator_bearing?(parts), do: Enum.any?(parts, &String.contains?(&1, @separator))

  # The Sprint 15 formula, byte for byte.
  defp joined(parts), do: parts |> Enum.join(@separator) |> digest()

  defp length_prefixed(parts),
    do: Enum.map(parts, &[Integer.to_string(byte_size(&1)), ":", &1])

  defp digest(iodata), do: :sha256 |> :crypto.hash(iodata) |> Base.encode16(case: :lower)

  defp date_str(nil), do: ""
  defp date_str(%Date{} = d), do: Date.to_iso8601(d)

  defp time_str(nil), do: ""
  defp time_str(%Time{} = t), do: Time.to_iso8601(t)

  defp decimal_str(nil), do: ""
  defp decimal_str(%Decimal{} = d), do: Decimal.to_string(d, :normal)

  defp security_key(nil), do: ""
  defp security_key(%{isin: isin}) when is_binary(isin) and isin != "", do: "isin:" <> isin
  defp security_key(%{name: name}) when is_binary(name), do: "name:" <> name
  defp security_key(_), do: ""
end
