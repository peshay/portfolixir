defmodule Portfolixir.Net.UrlPolicyTest do
  # Issue #762: the deny-by-default check every server-side fetch of a
  # caller-supplied or upstream-supplied URL passes before a socket opens.
  # The tables below are the invariant the closing act verifies.
  use ExUnit.Case, async: true

  alias Portfolixir.Net.FakeResolver
  alias Portfolixir.Net.Http
  alias Portfolixir.Net.UrlPolicy

  @opts [resolver: &FakeResolver.resolve/1]

  # `:ok`, or the reason the policy refuses the URL for.
  defp verdict(url, opts \\ []) do
    case UrlPolicy.check(url, opts ++ @opts) do
      {:error, {:url_not_allowed, reason}} -> reason
      :ok -> :ok
    end
  end

  # User story:
  # As an operator whose instance can be asked (by me, by my agent, or by a
  # third-party payload) to fetch a URL,
  # I want every such URL refused unless it is https to a public address,
  # so that the server can never be pointed at my router, my NAS or a cloud metadata endpoint.
  #
  # Acceptance criteria:
  # - Only https, however it is written; no userinfo, with or without a
  #   password; a host is required. Each refusal names its reason.
  # - A port, a query and a fragment are the caller's.
  # - A host is a name in ASCII, as the name service takes it, or an address,
  #   of at most 253 characters: what a log or the journal keeps of a URL is
  #   short and holds nothing but the host (#1501).
  test "a URL passes only as https with a host and without userinfo" do
    rows = [
      {"https://images.example.com/logo.png", :ok},
      {"HTTPS://IMAGES.example.com/logo.png", :ok},
      {"https://images.example.com:8443/logo.png?w=32#top", :ok},
      {"http://images.example.com/logo.png", :scheme},
      {"HTTP://images.example.com/logo.png", :scheme},
      {"ftp://images.example.com/logo.png", :scheme},
      {"file:///etc/passwd", :scheme},
      {"javascript:alert(1)", :scheme},
      {"//images.example.com/logo.png", :scheme},
      {"images.example.com/logo.png", :scheme},
      {"", :scheme},
      {nil, :scheme},
      {"https://user:pass@images.example.com/x.png", :userinfo},
      {"https://user:@images.example.com/x.png", :userinfo},
      {"https://user@images.example.com/x.png", :userinfo},
      {"https:///x.png", :host},
      {"https://xn--bcher-kva.example.com/x.png", :ok},
      {"https://my_bucket.example.com./x.png", :ok},
      {"https://#{String.duplicate("a.", 126)}a/x.png", :ok},
      {"https://#{String.duplicate("a.", 126)}aa/x.png", :host},
      {"https://images.example.com;token=abc/x.png", :host},
      {"https://images.example.com token/x.png", :host},
      {"https://images.example.com\n/x.png", :host},
      {"https://images%2Eexample.com/x.png", :host},
      {"https://b\u00FCcher.example.com/x.png", :host}
    ]

    assert for({url, expected} <- rows, verdict(url) != expected, do: {url, verdict(url)}) == []
  end

  # E25 S3, F32 (#888): the IANA special-purpose address registries, one row
  # per block: addresses inside it, its first one among them, then the public
  # addresses beside it.
  @blocks [
    {"0.0.0.0/8 this network", ["0.0.0.0", "0.1.2.3"], ["1.0.0.1"]},
    {"10.0.0.0/8 private", ["10.0.0.0", "10.0.0.5", "10.255.0.1"], ["9.255.255.254", "11.0.0.1"]},
    {"100.64.0.0/10 shared address space", ["100.64.0.0", "100.64.0.1", "100.127.255.254"],
     ["100.63.255.254", "100.128.0.1"]},
    {"127.0.0.0/8 loopback", ["127.0.0.1", "127.1.2.3", "127.255.0.1"],
     ["126.255.255.254", "128.0.0.1"]},
    {"169.254.0.0/16 link-local", ["169.254.0.1", "169.254.169.254"],
     ["169.253.255.254", "169.255.0.1"]},
    {"172.16.0.0/12 private", ["172.16.0.1", "172.31.255.254"], ["172.15.255.254", "172.32.0.1"]},
    {"192.0.0.0/24 IETF protocol assignments",
     ["192.0.0.0", "192.0.0.8", "192.0.0.9", "192.0.0.170"], ["192.0.1.1"]},
    {"192.0.2.0/24 documentation", ["192.0.2.0", "192.0.2.77"], ["192.0.1.255", "192.0.3.1"]},
    {"192.31.196.0/24 AS112-v4", ["192.31.196.1"], ["192.31.195.1", "192.31.197.1"]},
    {"192.52.193.0/24 AMT", ["192.52.193.1"], ["192.52.192.1", "192.52.194.1"]},
    {"192.88.99.0/24 deprecated 6to4 relay anycast", ["192.88.99.1"],
     ["192.88.98.1", "192.88.100.1"]},
    {"192.168.0.0/16 private", ["192.168.0.1", "192.168.1.20", "192.168.255.254"],
     ["192.167.255.254", "192.169.0.1"]},
    {"192.175.48.0/24 direct delegation AS112", ["192.175.48.1"],
     ["192.175.47.1", "192.175.49.1"]},
    {"198.18.0.0/15 benchmarking", ["198.18.0.1", "198.19.255.254", "198.19.255.255"],
     ["198.17.0.1", "198.20.0.1"]},
    {"198.51.100.0/24 documentation", ["198.51.100.1"], ["198.51.99.1", "198.51.101.1"]},
    {"203.0.113.0/24 documentation", ["203.0.113.1"], ["203.0.112.1", "203.0.114.1"]},
    {"224.0.0.0/4 multicast", ["224.0.0.1", "239.255.255.255"], ["223.255.255.254"]},
    {"240.0.0.0/4 reserved", ["240.0.0.1", "255.255.255.254"], []},
    {"255.255.255.255/32 limited broadcast", ["255.255.255.255"], []},
    {"ordinary IPv4", [], ["93.184.216.34"]},
    {"::1/128 loopback", ["::1"], []},
    {"::/128 unspecified", ["::"], []},
    {"::/96 IPv4-compatible (deprecated)", ["::5db8:d822", "::0808:0808", "::7f00:1"], []},
    {"::ffff:0:0/96 IPv4-mapped, judged by its IPv4", ["::ffff:10.0.0.1", "::ffff:c0a8:0101"],
     ["::ffff:5db8:d822"]},
    {"64:ff9b::/96 NAT64, judged by its IPv4", ["64:ff9b::7f00:1", "64:ff9b::c000:0201"],
     ["64:ff9b::5db8:d822"]},
    {"64:ff9b:1::/48 local-use IPv4/IPv6 translation", ["64:ff9b:1::", "64:ff9b:1::5db8:d822"],
     []},
    {"100::/64 discard-only", ["100::", "100::1:2:3:4"], []},
    {"100:0:0:1::/64 dummy prefix", ["100:0:0:1::", "100:0:0:1::5"], []},
    {"2001::/23 IETF protocol assignments", ["2001::", "2001:1::1", "2001:1ff::1"],
     ["2000:ffff::1", "2001:200::1"]},
    {"2001::/32 Teredo", ["2001:0:5db8:d822::1"], []},
    {"2001:2::/48 benchmarking", ["2001:2::1"], []},
    {"2001:3::/32 AMT", ["2001:3::1"], []},
    {"2001:4:112::/48 AS112-v6", ["2001:4:112::1"], []},
    {"2001:20::/28 ORCHIDv2", ["2001:20::1", "2001:2f::1"], []},
    {"2001:db8::/32 documentation", ["2001:db8::", "2001:db8:ffff::1"],
     ["2001:db7::1", "2001:db9::1"]},
    {"2002::/16 6to4, judged by its IPv4",
     ["2002:7f00:1::", "2002:c0a8:101::1", "2002:c633:6401::1"], ["2002:5db8:d822::1"]},
    {"2620:4f:8000::/48 direct delegation AS112", ["2620:4f:8000::1"],
     ["2620:4f:7fff::1", "2620:4f:8001::1"]},
    {"3fff::/20 documentation", ["3fff::", "3fff:fff::1"], ["3ffe:ffff::1", "3fff:1000::1"]},
    {"5f00::/16 segment routing SIDs", ["5f00::1"], []},
    {"fc00::/7 unique local", ["fc00::1", "fd12::1", "fdff::1"], []},
    {"fe80::/10 link-local", ["fe80::1", "febf::1"], []},
    {"fec0::/10 site-local (deprecated)", ["fec0::1"], []},
    {"ff00::/8 multicast", ["ff02::1", "ff0e::1"], []},
    {"outside 2000::/3", ["1234::1", "1fff::1", "4000::1", "8000::1", "e000::1"],
     ["2606:4700::1111", "2a00:1450:4001::200e"]}
  ]

  # User story:
  # As an operator whose instance fetches provider-supplied URLs,
  # I want the policy to treat an address as public only when it is ordinary
  # global unicast, in both address families,
  # so that no special-purpose range an upstream can name is mistaken for the
  # internet.
  #
  # Acceptance criteria:
  # - Every IANA special-purpose IPv6 block and everything outside 2000::/3 is
  #   refused; an IPv6 address counts as public only inside global unicast
  #   and outside those blocks.
  # - The embedded-IPv4 forms (IPv4-mapped, the well-known NAT64 prefix, 6to4)
  #   are judged by the IPv4 address they carry.
  # - Every IANA special-purpose IPv4 block is refused.
  # - Ordinary global unicast in both families still passes, up to the first
  #   address on either side of a block.
  test "every special-purpose block is refused, and the public addresses beside it pass" do
    host = fn literal -> if String.contains?(literal, ":"), do: "[#{literal}]", else: literal end

    wrong =
      for {block, inside, beside} <- @blocks,
          {literal, expected} <-
            Enum.map(inside, &{&1, :private_address}) ++ Enum.map(beside, &{&1, :ok}),
          verdict = verdict("https://#{host.(literal)}/x.png"),
          verdict != expected,
          do: {block, literal, verdict}

    assert wrong == []
  end

  # User story (security review 2026-10-12, H51):
  # As the operator whose instance fetches only what the outbound policy
  # allows,
  # I want a host the connect step would read as an address judged as that
  # address, whether or not the check resolves names,
  # so that a shorthand IPv4 form never passes as a name and reaches a local
  # address.
  #
  # Acceptance criteria:
  # - The shorthand forms of a loopback, private or unspecified address
  #   (fewer parts, one decimal number, octal, hex) are refused as
  #   :private_address under resolve: true and resolve: false.
  # - A host whose last label is a number but which reads as no address is
  #   refused as :host under both settings.
  # - The same forms of a public address pass, and so does a name that
  #   `resolve: false` leaves unresolved.
  # - The bounded client makes no request to a shorthand loopback form.
  test "judges IPv4 shorthand the way the connect path parses it" do
    rows = [
      private_address: ~w(127.1 2130706433 017700000001 0 0x7f000001 0x7f.1 10.1 0x0a.0.0.1
                          0177.0.0.1 192.168.257),
      host: ~w(1.2.3.999 4294967296 example.0x1f images.example.123),
      ok: ~w(93.184.216.34 1572395042 0x5db8d822)
    ]

    wrong =
      for {expected, hosts} <- rows,
          host <- hosts,
          resolve <- [true, false],
          verdict = verdict("https://#{host}/x.png", resolve: resolve),
          verdict != expected,
          do: {host, resolve, verdict}

    assert wrong == []
    assert verdict("https://unresolvable.test/x.png", resolve: false) == :ok

    test_pid = self()

    recorder = fn conn ->
      send(test_pid, {:requested, conn.host}) && Plug.Conn.send_resp(conn, 200, "")
    end

    assert Http.get(Http.new(max_bytes: 10, allowed_hosts: :any),
             url: "https://127.1/x",
             plug: recorder
           ) == {:error, {:url_not_allowed, :private_address}}

    refute_received {:requested, _host}
  end

  # User story:
  # As an operator whose instance fetches a URL by its host's name,
  # I want the name judged by every address it resolves to,
  # so that a public name with a private address among its answers reaches
  # nothing of mine.
  #
  # Acceptance criteria:
  # - A name with one non-public address, alone or beside a public one, in
  #   either family, is refused; so is a name that does not resolve.
  test "refuses hosts that resolve to non-public addresses, even partly" do
    rows = [
      private_address: ~w(internal.test lan.test loopback.test meta.test cgnat.test
                          v6loopback.test v6local.test v6mapped.test mixed.test),
      unresolvable: ~w(unresolvable.test)
    ]

    wrong =
      for {expected, hosts} <- rows,
          host <- hosts,
          verdict = verdict("https://#{host}/x.png"),
          verdict != expected,
          do: {host, verdict}

    assert wrong == []
  end

  # User story:
  # As the discovery job that receives an image URL from a provider's payload,
  # I want the URL confined to that provider's own image host,
  # so that a poisoned payload cannot redirect the fetch elsewhere.
  #
  # Acceptance criteria:
  # - An exact host entry matches that host only; a ".domain" entry matches
  #   its subdomains; matching is case-insensitive; :any skips the host check
  #   but not the address check.
  test "confines a URL to an allowed host list" do
    hosts = ["upload.wikimedia.org", ".coingecko.com"]

    rows = [
      {"upload.wikimedia.org", hosts, :ok},
      {"UPLOAD.wikimedia.org", hosts, :ok},
      {"coin-images.coingecko.com", hosts, :ok},
      {"coingecko.com", hosts, :host_not_allowed},
      {"wikimedia.org", hosts, :host_not_allowed},
      {"upload.wikimedia.org.evil.test", hosts, :host_not_allowed},
      {"evil.test", hosts, :host_not_allowed},
      {"anything.example", :any, :ok},
      {"internal.test", :any, :private_address}
    ]

    wrong =
      for {host, allowed, expected} <- rows,
          verdict = verdict("https://#{host}/x.png", allowed_hosts: allowed),
          verdict != expected,
          do: {host, allowed, verdict}

    assert wrong == []
  end
end
