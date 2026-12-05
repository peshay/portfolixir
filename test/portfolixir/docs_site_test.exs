defmodule Portfolixir.DocsSiteTest do
  # The documentation site's shell (Sprint 36, Lane S): one navigation per
  # language in board 01 A's order, and the layout that draws it.
  use ExUnit.Case, async: true

  @navigation_en "docs/_data/navigation.yml"
  @navigation_de "docs/_data/navigation_de.yml"

  # Board 01 A's areas, in its order.
  @groups_en [
    "Discover",
    "Get started",
    "Guides",
    "Look up",
    "Operate",
    "Agent and API",
    "Contribute"
  ]
  @groups_de [
    "Entdecken",
    "Loslegen",
    "Anleitungen",
    "Nachschlagen",
    "Betrieb",
    "Agent und API",
    "Mitwirken"
  ]

  # Board 01 A, column 3: a look-up page per screen, then the widget
  # catalogue.
  @look_up ~w(overview-and-dashboards wealth securities transactions accounts-and-depots
              classifications-and-targets tax risk predictions news imports exchange-rates
              interface audit-journal)

  # A German label may equal its English one only when it is the same word
  # in both languages.
  @same_words ["Start"]

  # Pages no navigation lists, each with its reason. The ADRs and the
  # development pages are English only and reached from „Mitwirken“ through
  # their index pages.
  @not_in_navigation %{
    "docs/product-documentation.md" =>
      "the old single handbook's address, kept so that a link to one of its anchors " <>
        "lands on the look-up page that holds the text now (Sprint 36 D-1, item 6)",
    "docs/de/product-documentation.md" =>
      "the German twin of the old handbook's address, kept for the same old links"
  }

  # User story (Sprint 36 S2):
  # As a reader of the documentation in English or in German,
  # I want one navigation in my language that lists every page of the site
  # in board 01's three ways in and its areas for operators, agents and
  # contributors,
  # so that no page is in no menu and the German site does not send me
  # through English menus.
  #
  # Acceptance criteria:
  # - docs/_data/navigation.yml (English) and docs/_data/navigation_de.yml
  #   (German) carry the seven areas in board 01 A's order, item for item
  #   the same pages: a German item points at the German page where one
  #   exists, else at the English one; an English item never points under
  #   /de/.
  # - Every page of a language (docs/**/*.md, the ADRs and the development
  #   pages aside, which are English only and reached from their index
  #   pages) is in its language's navigation, or registered with its reason.
  # - „Nachschlagen“ lists the fourteen look-up pages in board 01's order,
  #   then the widget catalogue.
  # - Every entry is a page of the site.
  test "every page of a language is in its navigation, in the board's areas" do
    en = navigation(@navigation_en)
    de = navigation(@navigation_de)

    assert Enum.map(en, & &1["title"]) == @groups_en
    assert Enum.map(de, & &1["title"]) == @groups_de

    for {en_group, de_group} <- Enum.zip(en, de) do
      assert length(en_group["items"]) == length(de_group["items"]),
             "#{en_group["title"]} and #{de_group["title"]} list different pages"

      for {en_item, de_item} <- Enum.zip(en_group["items"], de_group["items"]) do
        assert de_item["url"] == german_twin(en_item["url"]),
               "#{de_item["title"]}: #{de_item["url"]} is not the German twin of #{en_item["url"]}"
      end
    end

    for {path, items} <- [{@navigation_en, items(en)}, {@navigation_de, items(de)}],
        item <- items do
      source = source_of(item["url"])
      assert File.exists?(source), "#{path}: #{item["title"]} → #{item["url"]} has no page"
    end

    refute Enum.any?(items(en), &String.starts_with?(&1["url"], "/de/")),
           "the English navigation points at a German page"

    for {lang, nav, path} <- [{:en, en, @navigation_en}, {:de, de, @navigation_de}] do
      listed = nav |> items() |> Enum.map(&source_of(&1["url"])) |> MapSet.new()

      missing =
        for page <- pages(lang),
            not Map.has_key?(@not_in_navigation, page),
            not MapSet.member?(listed, page),
            do: page

      assert missing == [], "#{path} does not list: #{Enum.join(missing, ", ")}"
    end

    look_up = Enum.at(en, 3)["items"] |> Enum.map(& &1["url"])

    assert look_up ==
             Enum.map(@look_up, &"/handbook/#{&1}.html") ++ ["/guides/widgets.html"]

    for {page, reason} <- @not_in_navigation do
      assert File.exists?(page), "a registered page no longer exists: #{page}"
      assert String.length(reason) > 40
    end
  end

  # User story (Sprint 36 S2):
  # As a German reader,
  # I want every menu label in German,
  # so that the German site reads as one language (Sprint 36 D-1, item 3).
  #
  # Acceptance criteria:
  # - Every German group and item label differs from its English twin,
  #   unless it is listed as a word both languages share.
  # - The list of shared words names only words the navigation uses.
  test "every German label differs from its English one or is a shared word" do
    en = navigation(@navigation_en)
    de = navigation(@navigation_de)

    pairs =
      Enum.zip(en, de)
      |> Enum.flat_map(fn {en_group, de_group} ->
        [{en_group["title"], de_group["title"]}] ++
          Enum.zip(
            Enum.map(en_group["items"], & &1["title"]),
            Enum.map(de_group["items"], & &1["title"])
          )
      end)

    same =
      for {en_label, de_label} <- pairs,
          en_label == de_label,
          en_label not in @same_words,
          do: en_label

    assert same == [], "German labels left in English: #{Enum.join(same, ", ")}"

    used = for {label, label} <- pairs, do: label

    assert Enum.sort(@same_words) == Enum.sort(Enum.uniq(used)),
           "a shared word the navigation no longer uses"
  end

  # User story (Sprint 36 S2):
  # As a German reader,
  # I want the page around the text in German too -- the menu, its button,
  # the labels a screen reader reads, the footer,
  # so that nothing of the site's chrome stays English on a German page.
  #
  # Acceptance criteria:
  # - The layout picks the navigation by `page.lang`, for the sidebar and
  #   the phone's menu alike.
  # - Every word of the chrome comes from docs/_data/ui.yml, which has the
  #   same keys in English and German, each German text its own, and the
  #   layout or one of its includes uses every key.
  # - The layout carries no English chrome text of its own.
  test "the layout draws the navigation and its chrome in the page's language" do
    layout = File.read!("docs/_layouts/docs.html")
    ui = YamlElixir.read_from_file!("docs/_data/ui.yml")

    chrome =
      Enum.map_join(
        ["docs/_layouts/docs.html" | Path.wildcard("docs/_includes/*.html")],
        "\n",
        &File.read!/1
      )

    assert layout =~ "site.data.navigation_de"
    assert layout =~ "site.data.navigation"
    refute layout =~ "for group in site.data.navigation"
    assert length(Regex.scan(~r/for group in nav\b/, layout)) >= 2

    assert Map.keys(ui["en"]) |> Enum.sort() == Map.keys(ui["de"]) |> Enum.sort()

    for key <- Map.keys(ui["en"]) do
      refute ui["en"][key] == ui["de"][key] and ui["en"][key] not in @same_words,
             "ui.yml: #{key} is the same in both languages"

      assert chrome =~ ~r/ui\.#{key}\b/, "neither the layout nor an include uses ui.#{key}"
    end

    for english <- [
          ~s(aria-label="Documentation),
          "<summary>Documentation</summary>",
          "Portfolixir is local-first documentation",
          ~s(aria-label="Documentation language")
        ] do
      refute layout =~ english, "the layout carries English chrome: #{english}"
    end
  end

  # User story (Sprint 36 S5):
  # As a person who opens portfolixir.app for the first time, in English or
  # in German,
  # I want a start page that says in one sentence what Portfolixir is, shows
  # it, and leads me to install it or to see what it can do, in my words,
  # so that I am not met by a decision record, a variable or a module name
  # before I know what the product is for.
  #
  # Acceptance criteria:
  # - docs/index.md and docs/de/index.md are the start page in English and
  #   German, drawn wide without the sidebar (`shell: home`), each with the
  #   language-switcher front matter.
  # - Neither names an ADR, an environment variable, a module or Phoenix.
  # - Each leads to the install guide and to the features page by its two
  #   buttons, shows the six feature groups of board 02, each with a picture
  #   and a link, and says what Portfolixir is not, with a link to the
  #   features page's section on it.
  # - The technical facts the start page held before Sprint 36 stand in the
  #   home deployment guide in both languages: the UI password variable, the
  #   loopback bind, the refusal of a foreign Host, ADR-0045.
  test "the start page is written for people, in both languages" do
    pages = [
      {"docs/index.md", "en", "/guides/install.html", "/features.html",
       "/features.html#what-portfolixir-is-not"},
      {"docs/de/index.md", "de", "/de/guides/install.html", "/de/features.html",
       "/de/features.html#was-portfolixir-nicht-ist"}
    ]

    for {path, lang, install, features, not_section} <- pages do
      assert File.exists?(path), "#{path} does not exist"
      page = File.read!(path)

      for {word, pattern} <- [
            {"an ADR", ~r/ADR-?\d/},
            {"an environment variable", ~r/PORTFOLIXIR_\w+|PHX_\w+/},
            {"a module", ~r/Portfolixir\.[A-Z]\w+/},
            {"Phoenix", ~r/Phoenix/}
          ] do
        refute page =~ pattern, "#{path} names #{word}: #{inspect(Regex.run(pattern, page))}"
      end

      assert page =~ ~r/\A---\nlayout: docs\n/
      assert page =~ ~r/^shell: home$/m, "#{path} is not drawn as the start page"
      assert page =~ ~r/^lang: #{lang}$/m
      assert page =~ ~r{^lang_en: /index.html$}m
      assert page =~ ~r{^lang_de: /de/index.html$}m

      assert page =~ ~s(class="home-cta")
      assert page =~ ~s(href="{{ '#{install}' | relative_url }}")
      assert page =~ ~s(href="{{ '#{features}' | relative_url }}")
      assert page =~ ~s(href="{{ '#{not_section}' | relative_url }}")

      groups = Regex.scan(~r/<article class="home-group">.*?<\/article>/s, page)
      assert length(groups) == 6, "#{path} shows #{length(groups)} feature groups, not six"

      for [group] <- groups do
        assert group =~ "include screenshot.html", "#{path}: a group without its picture"
        assert group =~ "href=", "#{path}: a group without its link"
      end
    end

    for {path, facts} <- [
          {"docs/home-deployment.md",
           ["`PORTFOLIXIR_UI_PASSWORD`", "loopback", "refuses foreign `Host` names", "ADR-0045"]},
          {"docs/de/home-deployment.md",
           [
             "`PORTFOLIXIR_UI_PASSWORD`",
             "Loopback",
             "weist es fremde `Host`-Namen ab",
             "ADR-0045"
           ]}
        ],
        fact <- facts do
      assert path |> File.read!() |> String.replace(~r/\s+/, " ") =~ fact, "#{path} lacks #{fact}"
    end
  end

  # --- helpers ---------------------------------------------------------------

  defp navigation(path), do: YamlElixir.read_from_file!(path)

  defp items(navigation), do: Enum.flat_map(navigation, & &1["items"])

  # The German twin of an English page's url: under /de/ where a German page
  # exists, else the English page.
  defp german_twin(url) do
    german = "/de" <> url
    if File.exists?(source_of(german)), do: german, else: url
  end

  defp source_of(url) do
    path = url |> String.split("#") |> hd()
    "docs" <> String.replace_suffix(path, ".html", ".md")
  end

  # Every page of a language: docs/**/*.md with `lang: de` for German, every
  # other for English; the ADRs and the development pages are English only.
  defp pages(lang) do
    for page <- Path.wildcard("docs/**/*.md"),
        not String.starts_with?(page, ["docs/decisions/", "docs/development/"]),
        german?(page) == (lang == :de),
        do: page
  end

  defp german?(page) do
    case Regex.run(~r/\A---\n(.*?)\n---\n/s, File.read!(page)) do
      [_, front_matter] -> front_matter =~ ~r/^lang: de$/m
      nil -> false
    end
  end
end
