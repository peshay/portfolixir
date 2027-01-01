defmodule PortfolixirWeb.LinkDomainTest do
  # Sprint 29, N3/N4 (ADR-0056 E2), closing act F2: a link's domain as a
  # screen shows it must be the host the browser opens. Elixir's
  # `URI.parse/1` reads RFC 3986, a browser the WHATWG URL standard, and
  # the two disagree on a backslash: a browser reads `\` in an http(s)
  # link's authority as `/`, so `https://attacker.example\@ir.example/`
  # opens `attacker.example` where RFC 3986 reads the host `ir.example`.
  # Synthetic hosts only.
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias PortfolixirWeb.LinkDomain

  # It reads every compiled module of the web layer.
  @moduletag :sweep

  # User story (Sprint 30 plan, F2; ADR-0056 E2):
  # As the operator reading an entry's or a story's source,
  # I want the domain shown to be the one the link opens,
  # so that a crafted link cannot show a trusted domain and open another.
  #
  # Acceptance criteria:
  # - A link with a backslash in its authority (between `//` and the first
  #   `/`, `?` or `#`) reads „link“, never a host; a backslash after the
  #   authority leaves the host shown.
  # - Any other link with a host reads that host, lower-cased, whatever its
  #   scheme's case, userinfo, port or brackets; one without reads „link“.
  test "a backslash in the authority reads „link“, not a host" do
    assert_domains([
      {"https://attacker.example\\@ir.example/report", "link"},
      {"https://attacker.example\\ir.example/report", "link"},
      {"https://ir.example\\", "link"},
      {"http://user\\@ir.example?q=1", "link"},
      {"https://IR.Example/a\\b", "ir.example"},
      {"https://ir.example/report?x=a\\@b.example", "ir.example"}
    ])
  end

  test "a link reads its host, lower-cased, and „link“ without one" do
    assert_domains([
      {"https://ir.example/report", "ir.example"},
      {"HTTPS://IR.example", "ir.example"},
      {"//ir.example/protocol-relative", "ir.example"},
      {"https://user:pw@ir.example:8443/a?b#c", "ir.example"},
      {"http://[2001:db8::1]/report", "2001:db8::1"},
      {"ftp://files.example", "files.example"},
      {"mailto:ir@ir.example", "link"},
      {"ir.example/report", "link"},
      {"/report", "link"},
      {"https:ir.example", "link"},
      {"", "link"}
    ])
  end

  # User story (ADR-0056 E2):
  # As the operator reading an entry's or a story's source,
  # I want a link's domain shown only when a browser opens it as written,
  # so that the text beside a finding is the place the link leads to.
  #
  # Acceptance criteria:
  # - A host of letters, digits, dots, hyphens and underscores, or an IPv6
  #   address, is shown, lower-cased.
  # - Any other host reads „link“: a browser decodes `%2E` to a dot, reads
  #   `。` as one, drops a soft hyphen and writes an accented name in its
  #   punycode form, so the host it opens is spelled otherwise.
  test "a host a browser spells otherwise reads „link“" do
    for {what, host} <- [
          {"a percent-encoded dot", "ir%2Eexample"},
          {"a percent-encoded letter", "%61ttacker.example"},
          {"a percent-encoded slash", "ir.example%2F.attacker.example"},
          {"an ideographic full stop", "ir\u3002example"},
          {"a full-width full stop", "ir\uFF0Eexample"},
          {"full-width letters", "\uFF49\uFF52.example"},
          {"a soft hyphen", "i\u00ADr.example"},
          {"a direction override", "ir\u202E.example"},
          {"a letter of another alphabet", "\u0456r.example"},
          {"an accented name", "b\u00FCcher.example"},
          {"a tab", "ir\t.example"},
          {"a character no host holds", "ir.example;attacker.example"}
        ] do
      assert LinkDomain.of("https://#{host}/report") == "link", what
    end

    for {host, shown} <- [
          {"xn--bcher-kva.example", "xn--bcher-kva.example"},
          {"Files_1.IR-7.example", "files_1.ir-7.example"},
          {"192.0.2.7", "192.0.2.7"},
          {"[2001:DB8::1]:8443", "2001:db8::1"},
          {"[::ffff:192.0.2.7]", "::ffff:192.0.2.7"}
        ] do
      assert LinkDomain.of("https://#{host}/report") == shown, host
    end
  end

  # User story (ADR-0056 E2):
  # As the operator reading a source beside a finding,
  # I want the whole domain, however long it is,
  # so that its end, which says whose it is, is never the part left out.
  #
  # Acceptance criterion:
  # - A host of 253 bytes, the longest a domain name can be, is shown whole.
  test "the longest domain is shown whole, its end included" do
    host =
      "www.ir.example." <>
        String.duplicate(String.duplicate("a", 30) <> ".", 7) <> "attacker.example"

    host = String.pad_leading(host, 253, "w")
    assert byte_size(host) == 253

    assert LinkDomain.of("https://#{host}/report") == host
  end

  defp assert_domains(rows) do
    wrong = for {url, shown} <- rows, (got = LinkDomain.of(url)) != shown, do: {url, got}
    assert wrong == []
  end

  # Who may read the host of an address in the web layer, and of which one.
  @host_readers %{
    "PortfolixirWeb.LinkDomain.of/1" => "a stored link's, for every page that shows one",
    "PortfolixirWeb.HostGuard.call/2" => "the request's, against the configured hosts",
    "PortfolixirWeb.FetchSite.labelled_origin?/1" => "the request's, to tell a local address",
    "PortfolixirWeb.FetchSite.own_referer?/1" => "the request's and its Referer's, compared",
    "PortfolixirWeb.ContentSecurityPolicy.parsed_host/1" =>
      "the request's, for the socket's origin in the page's policy",
    "PortfolixirWeb.Api.V1.DeleteParamsGuard.takes/1" => "the request's, to find its route",
    "PortfolixirWeb.Api.V1.BasisParam.route/1" => "the request's, to find its route",
    "PortfolixirWeb.LiveIdRange.path_params/2" => "the page's own address, to find its route",
    "PortfolixirWeb.Endpoint.host/0" => "the instance's own, as Phoenix.Endpoint generates it",
    "PortfolixirWeb.Router.call/2" => "the request's, as Phoenix.Router generates it",
    "PortfolixirWeb.Gettext.de_default_lgettext/3" =>
      "none: the chain source's name in the sentences that state it"
  }

  # User story (ADR-0056 E2):
  # As the operator reading a source on any page,
  # I want every page to name a link's domain through LinkDomain,
  # so that a new page keeps the rule above without repeating it.
  #
  # Acceptance criteria:
  # - No function of the web layer reads the `host` or the `authority` of an
  #   address but those registered with the address they read.
  # - It is read from the compiled modules, where a template's expression is
  #   code like any other: by its dot, by a match, by its key.
  test "a page names a link's domain through LinkDomain" do
    ebin = Application.app_dir(:portfolixir, "ebin")

    readers =
      for module <- Application.spec(:portfolixir, :modules),
          beam = to_charlist("#{ebin}/#{module}.beam"),
          reader <- host_readers(module, definitions(module, beam)),
          do: reader

    unregistered = Enum.sort(readers -- Map.keys(@host_readers))

    assert unregistered == [],
           "reads an address's host: #{inspect(unregistered)}. A stored link's domain comes " <>
             "from PortfolixirWeb.LinkDomain.of/1; another address is registered here"

    assert Map.keys(@host_readers) -- readers == [], "registered, and reads no host"
  end

  test "the reading finds a host however a page asks for it" do
    [{module, beam}] =
      Code.compile_string(~S"""
      defmodule PortfolixirWeb.SyntheticHostReader do
        @compile {:debug_info, true}
        use Phoenix.Component

        def dot(url), do: URI.parse(url).host
        def authority(url), do: URI.new!(url).authority
        def piped(url), do: url |> URI.parse() |> Map.get(:host, "link")
        def fetched(url), do: url |> URI.parse() |> Map.fetch!(:host)
        def indexed(url), do: :uri_string.parse(url)[:host]
        def taken(url), do: url |> URI.parse() |> Map.take([:host, :port])
        def captured(urls), do: urls |> Enum.map(&URI.parse/1) |> Enum.map(& &1.host)
        def head(%URI{host: host}), do: host

        def matched(url) do
          %{host: host} = URI.parse(url)
          host
        end

        def branched(url) do
          case URI.new(url) do
            {:ok, %URI{host: host}} -> host
            _none -> nil
          end
        end

        def chained(url) do
          with {:ok, %{authority: authority}} <- URI.new(url), do: authority
        end

        def template(assigns) do
          ~H"<a href={@url}><%= URI.parse(@url).host %></a>"
        end

        def attribute(assigns) do
          ~H"<a href={@url} title={URI.parse(@url).host}>{@url}</a>"
        end

        def path(url), do: URI.parse(url).path
        def local(url), do: URI.to_string(%{URI.parse(url) | host: nil, authority: nil})
        def sentence(name), do: PortfolixirWeb.Gettext |> Gettext.dgettext("default", "%{host}", host: name)
      end
      """)

    found = for reader <- host_readers(module, definitions(module, beam)), do: reader

    assert Enum.sort(found) ==
             Enum.sort(
               for name <-
                     ~w(dot authority piped fetched indexed taken captured head matched branched
                        chained template attribute),
                   do: "PortfolixirWeb.SyntheticHostReader.#{name}/1"
             )
  end

  # The functions of a compiled web module with their expanded clauses; none
  # for a module that is not of the web layer.
  defp definitions(module, beam) do
    {:ok, {^module, debug_info: {:debug_info_v1, backend, data}}} =
      :beam_lib.chunks(beam, [:debug_info])

    {:ok, %{definitions: definitions}} = backend.debug_info(:elixir_v1, module, data, [])
    if inspect(module) =~ ~r/\APortfolixirWeb(\.|\z)/, do: definitions, else: []
  end

  defp host_readers(module, definitions) do
    for {{name, arity}, _kind, _meta, clauses} <- definitions,
        Enum.any?(clauses, fn {_meta, head, guards, body} ->
          names_host?(head) or LibSource.found?([guards, body], &reads_host?/1)
        end),
        do: "#{inspect(module)}.#{name}/#{arity}"
  end

  # `uri.host`; `:host` handed to a call, alone or in a list; a match on the key.
  defp reads_host?({{:., _, [_uri, part]}, _, []}) when part in [:host, :authority], do: true
  defp reads_host?({{:., _, _}, _, [_ | _] = arguments}), do: Enum.any?(arguments, &host_key?/1)

  defp reads_host?({match, _, [pattern, _value]}) when match in [:=, :<-],
    do: names_host?(pattern)

  defp reads_host?({:->, _, [patterns, _body]}), do: names_host?(patterns)
  defp reads_host?(_node), do: false

  defp names_host?(pattern) do
    LibSource.found?(pattern, fn
      {:%{}, _, pairs} -> Enum.any?(pairs, &match?({key, _} when key in [:host, :authority], &1))
      _node -> false
    end)
  end

  defp host_key?(keys) when is_list(keys), do: Enum.any?(keys, &host_key?/1)
  defp host_key?(key), do: key in [:host, :authority]
end
