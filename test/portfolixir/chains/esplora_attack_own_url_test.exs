defmodule Portfolixir.Chains.EsploraAttackOwnUrlTest do
  # Sprint 29, H2, the closing act's security lens (D-8 item 5): the
  # operator's own Esplora URL attacked. Not async: each test sets the
  # adapter's application environment. Which own URLs are refused is
  # esplora_test.exs and test/portfolixir/net/url_policy_test.exs.
  use ExUnit.Case, async: false

  import Portfolixir.EsploraFixtures

  alias Portfolixir.Chains.Esplora

  @now ~U[2026-11-12 12:00:00Z]
  @tip 870_000

  setup do
    saved = Application.get_env(:portfolixir, Esplora)
    on_exit(fn -> Application.put_env(:portfolixir, Esplora, saved) end)
    %{saved: saved}
  end

  defp configure(saved, changes),
    do: Application.put_env(:portfolixir, Esplora, Keyword.merge(saved, changes))

  defp read, do: Esplora.read(&[&1, &1 - 2016], now: @now)

  defp requested do
    receive do
      {:esplora, host, path} -> [{host, suffix(path)} | requested()]
    after
      0 -> []
    end
  end

  # User story:
  # As the operator,
  # I want an own URL's path, port or case never to reach another host,
  # so that the own URL's one host is all its client can reach.
  #
  # Acceptance criteria:
  # - A base with dot segments, an encoded slash or an `@` in its path asks
  #   only the own host.
  # - A port on a public host is the operator's choice and is used; the
  #   host is still the only one asked.
  # - An uppercase host is the same host.
  describe "an own URL's path, port and case" do
    for url <- [
          "https://node.example.com/api/../../x",
          "https://node.example.com/%2e%2e/%2fapi",
          "https://node.example.com/api/@elsewhere.example.com",
          "https://node.example.com:8443/api",
          "https://NODE.Example.COM/api"
        ] do
      test "#{url} asks its own host only", %{saved: saved} do
        configure(saved, own_url: unquote(url))
        serve(%{"node.example.com" => {:chain, @tip}, "NODE.Example.COM" => {:chain, @tip}})

        assert {:ok, %{source: :own}} = read()

        hosts = requested() |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
        assert Enum.map(hosts, &String.downcase/1) == ["node.example.com"]
      end
    end
  end
end
