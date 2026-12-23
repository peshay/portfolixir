defmodule Portfolixir.CredentialName do
  @moduledoc """
  Whether a name says that what stands under it is a credential: a password, a
  key, a token, a login. The gates that read names ask here, so that a stored
  column (`scope_b1_no_stored_credentials_test.exs`) and an environment variable
  (`scope_b2_outbound_chokepoint_test.exs`) are judged by one list.

  It reads names; `scope_b1_no_stored_credentials_test.exs` says what keeps a
  value out.
  """

  # A name matches when one of its snake_case or CamelCase words is in this list,
  # alone or in its plural, so `pinned` or `tangent` never match `pin` or `tan`.
  @words ~w(
    password passwd passphrase passcode pincode pwd pin tan otp totp hotp mfa
    secret token credential cred login logon username apikey privkey passkey
    mnemonic cookie bearer jwt oauth oauth2 auth authorization saml sso certificate
    cert keystore truststore pem pfx p12 salt
  )

  # What an unmistakable word fuses to without a break (`PGPASSWORD`,
  # `refreshtoken`), and the words that only begin like one.
  @stems ~w(password passwd passphrase passcode secret token credential oauth
            keystore apikey accesskey encryptionkey privatekey secretkey sessionkey
            signingkey)
  @innocent ~r/\A(?:tokeni[sz]|secretar)/

  # Two words that are innocent on their own (a settings `key`, a `session` of
  # trading, a Portfolio Performance `online_id`) and mean a credential together.
  @phrases for(
             word <- ~w(access api cipher client consumer decryption encryption hmac master
                        private rsa secret session shared signing ssh wallet webhook),
             do: [word, "key"]
           ) ++
             [
               ~w(auth code),
               ~w(access code),
               ~w(backup code),
               ~w(recovery code),
               ~w(recovery phrase),
               ~w(seed phrase),
               ~w(online banking),
               ~w(pass phrase),
               ~w(session id),
               ~w(sign in),
               ~w(user name)
             ]

  @doc "Whether `name`, a field, column, key, module or variable, names a credential."
  @spec credential?(String.t() | atom()) :: boolean()
  def credential?(name) do
    words = words(name)

    Enum.any?(words, &(&1 in @words or singular(&1) in @words or fused?(&1))) or
      words
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.any?(fn [first, last] ->
        [first, last] in @phrases or [first, singular(last)] in @phrases
      end)
  end

  defp fused?(word), do: word =~ ~r/#{Enum.join(@stems, "|")}/ and not (word =~ @innocent)

  defp singular(word), do: String.replace_suffix(word, "s", "")

  # `OnlineBankingPin`, `online_banking_pin` and `online-banking.pin` all read as
  # ["online", "banking", "pin"]; an acronym fused to the next word splits off it
  # (`APIToken` reads as ["api", "token"]), as Elixir spells acronyms.
  defp words(name) do
    name
    |> to_string()
    |> String.replace(~r/([A-Z]+)([A-Z][a-z])/, "\\1_\\2")
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/, trim: true)
  end
end
