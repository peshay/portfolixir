defmodule Portfolixir.Invariants.NoExternalFontHostTest do
  use ExUnit.Case, async: true

  # Sprint 30 F1 (#1221; plan D-4, D-1 criterion 1): the app ships its own
  # Inter, and no page may ask another host for a font or a stylesheet. The
  # CSP's `font-src 'self'` would refuse such a font in the browser, but
  # only after the page asked: the request itself would already have told
  # a font host that this instance was opened, and from where. So the
  # sources are read here: every stylesheet and script the endpoint serves,
  # and every module of the web layer (the layouts and templates).
  #
  # What it refuses in each of them, for a stylesheet, a script and an inline
  # style all name a source in the same way:
  # - a `url(…)` or an `@import` that names a scheme other than `data:` or
  #   starts with `//` (another origin);
  # - a `FontFace` whose source is not the app's own, written out;
  # - a `<link>` whose `href` names another origin, or a script that sets an
  #   element's `href` or `src` to one;
  # - a known web-font host's name;
  # and in a script file or a stylesheet, which link to nothing, any quoted
  # address elsewhere.
  #
  # Runs in the test job: it reads files and needs no browser.

  @font_hosts ~w(
    fonts.googleapis.com fonts.gstatic.com use.typekit.net p.typekit.net
    fonts.bunny.net rsms.me fonts.cdnfonts.com fast.fonts.net
    cdn.jsdelivr.net unpkg.com cdnjs.cloudflare.com
  )

  # A CSS url() or @import target, quoted or not, in any case and as tight as a
  # minifier writes it; `logo_url(…)` is a function and `new URL(…)` a script's
  # own object.
  @css_url ~r/(?:(?<![\w.]|new )url\(\s*\\?["']?|@import\s*["'])([^"')\s]+)/i
  # A font a script loads, its source not `url(/…)` in quotes.
  @font_face ~r/\bFontFace\s*\((?!\s*["'`][^"'`]*["'`]\s*,\s*(["'`])url\(\s*\\?["']?\/(?!\/))/
  # A <link …> tag's href, and an address a script gives an element.
  @link_href ~r/<link\b[^>]*\bhref=["']([^"']+)["']/
  @set_address ~r/(?:\.(?:href|src)\s*=(?!=)\s*|\bsetAttribute\(\s*["'](?:href|src)["']\s*,\s*)["'`]([^"'`]+)/
  # Any quoted address with a host.
  @quoted_address ~r/["'`]((?:[a-zA-Z][a-zA-Z0-9+.-]*:)?\/\/[^"'`\s]+)/

  # User story (Sprint 30 F1, #1221):
  # As an operator who runs the instance on my own machine,
  # I want no page to fetch a font or a stylesheet from another host,
  # so that opening the app tells no font service that I did.
  #
  # Acceptance criteria:
  # - No stylesheet, drawing, script or web-layer module names an external
  #   url() or @import, loads a font whose source it does not write out as the
  #   app's own, or names a web-font host.
  # - No template links a stylesheet, a font or an icon on another origin, and
  #   no script points an element there.
  test "no page asks another host for a font or a stylesheet" do
    files =
      Path.wildcard("priv/static/**/*.{css,js,svg}") ++
        Path.wildcard("lib/portfolixir_web/**/*.{ex,heex,eex}")

    assert Enum.any?(files, &String.ends_with?(&1, "priv/static/app.css"))

    found = for file <- files, violation <- violations(file, File.read!(file)), do: violation

    assert found == [],
           "a page would ask another host for a font or a stylesheet:\n" <>
             Enum.join(found, "\n")
  end

  # The attack cases: each way of reaching another host is refused, so a
  # clean tree cannot pass vacuously.
  test "the check refuses an external font, stylesheet or link" do
    assert violations("app.css", ~s|@font-face { src: url("/fonts/a.woff2?vsn=1"); }|) == []
    assert violations("app.css", ~s|.a { background: url("data:image/svg+xml,x"); }|) == []
    assert violations("app.css", ~s|.a { mask: url(#clip); }|) == []
    assert violations("layout.ex", ~s|<link rel="stylesheet" href="/app.css" />|) == []

    own_font = ~s|new FontFace("Inter", "url('/fonts/a.woff2')");|
    assert violations("theme.js", own_font) == []
    assert violations("layout.ex", own_font) == []
    assert violations("layout.ex", ~s|<img src={logo_url("https://example.test/a.png")} />|) == []
    assert violations("layout.ex", ~s|<a href="https://example.test/docs">Docs</a>|) == []
    assert violations("layout.ex", ~s|new URL("https://example.test/docs").host|) == []

    refused = [
      {"app.css", ~s|@font-face { src: url(https://example.test/inter.woff2); }|},
      {"app.css", ~s|@font-face { src: url('//example.test/inter.woff2'); }|},
      {"app.css", ~s|@import "https://example.test/fonts.css";|},
      {"app.css", ~s|@import url(http://example.test/fonts.css);|},
      {"theme.js", ~s|const href = "https://fonts.googleapis.com/css2?family=Inter";|},
      {"layout.ex", ~s|<link rel="preconnect" href="https://fonts.gstatic.com" />|},
      {"layout.ex", ~s|<link rel="stylesheet" href="//example.test/inter.css" />|},
      {"layout.ex", ~s|<link href="http://example.test/a.css" rel="stylesheet">|},
      {"theme.js", ~s|new FontFace("Inter", "url(https://example.test/inter.woff2)").load();|},
      {"layout.ex", ~s|new FontFace("Inter", "url('//example.test/inter.woff2')").load();|},
      {"layout.ex", ~s|new FontFace("Inter", source).load();|},
      {"app.css", ~s|@font-face{font-family:Inter;src:url(https://example.test/inter.woff2)}|},
      {"app.css", ~s|.a{background:url("//example.test/a.png")}|},
      {"app.css", ~s|.a{background:URL(https://example.test/a.png)}|},
      {"app.css", ~s|@import"https://example.test/fonts.css";|},
      {"app.css", ~s|.a { background: image-set("https://example.test/a.png" 1x); }|},
      {"layout.ex", ~s|<b style="background: url(https://example.test/a.png)"></b>|},
      {"layout.ex", ~s|<b style="background:url(https://example.test/a.png)"></b>|},
      {"layout.ex", ~s|<style>@import "https://example.test/fonts.css";</style>|},
      {"layout.ex", ~s|link.href = "https://example.test/inter.css";|},
      {"layout.ex", ~s|link.setAttribute("href", "//example.test/inter.css");|},
      {"theme.js", ~s|var host = "https://example.test"; load(host + "/inter.css");|},
      {"icon.svg", ~s|<style>rect { fill: url("https://example.test/a.svg#p"); }</style>|}
    ]

    for {file, source} <- refused do
      assert violations(file, source) != [], "not refused: #{source}"
    end
  end

  defp violations(file, source) do
    patterns = [@css_url, @link_href, @set_address]

    patterns =
      if String.ends_with?(file, [".js", ".css"]),
        do: [@quoted_address | patterns],
        else: patterns

    addresses =
      for pattern <- patterns,
          [target] <- Regex.scan(pattern, source, capture: :all_but_first),
          external?(target),
          do: "#{file}: #{target}"

    fonts =
      if source =~ @font_face,
        do: ["#{file}: a FontFace whose source is not the app's own, written out"],
        else: []

    hosts =
      for host <- @font_hosts, String.contains?(source, host), do: "#{file}: names #{host}"

    Enum.uniq(addresses) ++ fonts ++ hosts
  end

  defp external?("//" <> _), do: true

  defp external?(target) do
    case Regex.run(~r/^([a-zA-Z][a-zA-Z0-9+.-]*):/, target) do
      [_, scheme] -> String.downcase(scheme) != "data"
      nil -> false
    end
  end
end
