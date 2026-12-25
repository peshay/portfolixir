defmodule PortfolixirWeb.LocaleTest do
  # `PortfolixirWeb.Locale` alone: which language a request is answered in, and
  # which one the page's live socket and its next pages open in. Which requests
  # may change the remembered language is fetch_site_test.exs; the switch in
  # the top bar is live/navigation_test.exs, where its links lead
  # privacy_mode_test.exs.
  use ExUnit.Case, async: true

  import PortfolixirWeb.PreferenceCookieHelpers, only: [browser_request: 2]

  alias PortfolixirWeb.Locale

  @german "de-DE,de;q=0.9,en;q=0.8"

  # User story:
  # As the operator,
  # I want the app in my browser's language until I pick one, and then in that
  # one,
  # so that I neither set a language first nor pick it twice.
  #
  # Acceptance criteria:
  # - The address's language comes first, then the remembered one, then the
  #   first the browser asks for that the app speaks, then English.
  # - One the app does not speak is no choice.
  # - What the session held before never counts: it is written from the rest.
  # - Another site's link is answered in the language it names, and the
  #   session keeps the operator's own.
  test "the address, then the choice, then the browser, then English" do
    for {name, query, cookie, browser, site, page, session} <- [
          {"nothing says one", "", nil, nil, "none", "en", "en"},
          {"the browser's", "", nil, @german, "none", "de", "de"},
          {"the browser's second", "", nil, "fr-FR,fr;q=0.9,DE;q=0.5,en;q=0.4", "none", "de",
           "de"},
          {"none the app speaks", "", nil, "fr-FR,fr;q=0.9", "none", "en", "en"},
          {"the choice", "", "en", @german, "none", "en", "en"},
          {"the other choice", "", "de", nil, "none", "de", "de"},
          {"the address's", "locale=de", "en", nil, "same-origin", "de", "de"},
          {"the address's, with a region", "locale=%20DE-at", nil, nil, "none", "de", "de"},
          {"an address's the app does not speak", "locale=fr", "de", nil, "none", "de", "de"},
          {"an address's list", "locale[]=en", nil, @german, "none", "de", "de"},
          {"another site's", "locale=de", "en", nil, "cross-site", "de", "en"},
          {"another site's, before any choice", "locale=en", nil, @german, "cross-site", "en",
           "de"}
        ],
        stale <- ["en", "de"] do
      conn = request(query, cookie, browser, site, stale)
      spoken = {conn.assigns.locale, Gettext.get_locale(PortfolixirWeb.Gettext)}

      assert {name, stale, spoken, Plug.Conn.get_session(conn, "locale")} ==
               {name, stale, {page, page}, session}
    end
  end

  defp request(query, cookie, browser, site, stale) do
    ("/?" <> query)
    |> browser_request(
      cookies: %{"portfolixir_locale" => cookie},
      headers: [{"accept-language", browser}, {"sec-fetch-site", site}],
      session: %{"locale" => stale}
    )
    |> Locale.call(Locale.init([]))
  end
end
