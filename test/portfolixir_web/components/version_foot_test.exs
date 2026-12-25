defmodule PortfolixirWeb.Components.VersionFootTest do
  # FR-55 (#1429), Sprint 28 V2, board
  # `ux-design-2026-11-08-sprint28/04-version` (plan D-6): the version at the
  # foot of the sidebar, which on a phone is the bottom of the menu sheet. How
  # it looks is measured by test/browser/rail_persists_test.exs; that nothing
  # in the app calls out for it, test/invariants/scope_b2_outbound_chokepoint_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, open: 2, text: 2, texts: 2, texts: 3]

  alias Portfolixir.BuildVersion
  alias PortfolixirWeb.AppShell

  @commit "3cba116e0f4a5b6c7d8e9f00112233445566778a"

  defp version(:release),
    do: BuildVersion.resolve(%{"PORTFOLIXIR_VERSION" => "2026.11.12"}, nil)

  defp version(:build) do
    git = %{commit: @commit, branch: "main", tag: nil, committed_on: ~D[2026-11-08]}
    BuildVersion.resolve(%{}, git)
  end

  defp version(:unknown), do: BuildVersion.resolve(%{}, nil)

  defp foot(kind, locale) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(&AppShell.version_foot/1, version: version(kind))
    end)
  end

  # User story (FR-55, board 04 ①; plan D-8, carry-forward 2):
  # As the operator looking at the menu,
  # I want its foot to name the version this instance was built from, linked
  # to what explains it, and to load nothing by itself,
  # so that I know which release is installed and can read its notes, and
  # GitHub hears of my instance only when I follow the link.
  #
  # Acceptance criteria:
  # - Each row: a version, the page's language and the value under the label
  #   "Version". A release reads its calendar tag and links its release notes;
  #   a build reads branch · short hash · the commit's date in the page's
  #   language and links the commit; unknown links nothing.
  # - The link opens in a new tab with no referrer; its arrow is not read out.
  # - The foot holds no element that loads a resource.
  test "the foot names the version and links what explains it" do
    release = "https://github.com/peshay/portfolixir/releases/tag/2026.11.12"
    commit = "https://github.com/peshay/portfolixir/commit/#{@commit}"

    for {kind, locale, value, link} <- [
          {:release, "en", "2026.11.12", {release, "Release notes on GitHub"}},
          {:release, "de", "2026.11.12", {release, "Versionshinweise auf GitHub"}},
          {:build, "en", "main · 3cba116 · 2026-11-08", {commit, "Commit on GitHub"}},
          {:build, "de", "main · 3cba116 · 08.11.2026", {commit, "Commit auf GitHub"}},
          {:unknown, "en", "unknown", nil},
          {:unknown, "de", "unbekannt", nil}
        ] do
      foot = foot(kind, locale)
      row = {kind, locale}

      assert {row, text(foot, "#sidebar-version > .sidebar-version__label")} == {row, "Version"}

      if link do
        [arrow] = texts(foot, "a > .sidebar-version__ext[aria-hidden='true']")
        assert {row, texts(foot, "a.sidebar-version__text", sep: "")} == {row, [value <> arrow]}
        assert {row, {attribute(foot, "a", "href"), attribute(foot, "a", "title")}} == {row, link}
        assert attribute(foot, "a", "rel") == "noopener noreferrer"
        assert attribute(foot, "a", "target") == "_blank"
      else
        assert {row, texts(foot, "a")} == {row, []}
        assert {row, text(foot, ".sidebar-version__text")} == {row, value}
        assert "sidebar-version__unknown" in classes(foot, ".sidebar-version__text")
      end

      loading = "[src], [srcset], [poster], [data], link, img, script, iframe"
      assert {row, foot |> document() |> Floki.find(loading)} == {row, []}
    end
  end

  # User story (FR-55, board 04 ① and ②):
  # As the operator on any page, on a desk or on a phone,
  # I want the foot in the menu itself, under „Abmelden“ when the login is
  # on, and not in the top bar,
  # so that it is where the board puts it and the phone's menu sheet shows
  # it at its bottom.
  #
  # Acceptance criteria:
  # - A shell page renders the compiled version's foot as the sidebar's last
  #   child; the phone's menu is that sidebar opened, so it is there too.
  test "the shell carries the compiled version at the sidebar's foot", %{conn: conn} do
    page = conn |> open("/") |> document()
    current = BuildVersion.current()

    named =
      case current.kind do
        :unknown -> "unknown"
        :release -> current.value
        :build -> BuildVersion.short(current.commit)
      end

    assert text(page, "#app-sidebar > #sidebar-version:last-child .sidebar-version__text") =~
             named

    assert Floki.find(page, ".topbar #sidebar-version") == []
  end
end
