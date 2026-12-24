defmodule Portfolixir.Invariants.CspInlineScriptTest do
  # Issue #382: the browser pages run under a Content-Security-Policy whose
  # script-src is 'self' plus a per-request nonce. An inline handler would be
  # blocked by it, a page failing silently in the browser, so it fails the
  # build here instead. The header and the nonce of each inline script are
  # read from the answered pages in
  # `test/portfolixir_web/plugs/content_security_policy_test.exs`.
  use ExUnit.Case, async: true

  # User story:
  # As the maintainer,
  # I want no template to carry an inline event handler or a javascript: URL,
  # so that script-src can stay without 'unsafe-inline' and a control that
  # needs script is wired through a data attribute and the layout's listeners.
  test "no web template carries an inline event handler or a javascript: URL" do
    sources = Path.wildcard("lib/portfolixir_web/**/*.{ex,heex}")
    refute Enum.empty?(sources)

    for path <- sources do
      source = File.read!(path)

      refute Regex.match?(
               ~r/\son(click|change|submit|input|load|error|key[a-z]*|mouse[a-z]*|focus|blur)=/,
               source
             ),
             "#{path} carries an inline event handler"

      refute source =~ ~s(href="javascript:), "#{path} carries a javascript: URL"
    end
  end
end
