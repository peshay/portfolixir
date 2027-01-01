defmodule Portfolixir.CrashDocsTest do
  # What the API reference and the handbook say of the crash windows, held
  # against what the routes answer and what the screen says (ADR-0058 §9,
  # amendment F2 to F4; FR-54). That both references name every route and
  # every tool stands in api_docs_test.exs.
  # group: :crash_benchmark -- the crash benchmark is one settings row for the
  # instance (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Portfolixir.CrashFixtures,
    only: [choose_crash_benchmark!: 1, crash_world!: 0, manual_window!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2, api_errors: 2, api_request: 3]

  alias Portfolixir.DocsHandbook

  @crashes "/api/v1/crashes"
  @api {"docs/integration/api-and-mcp.md", "### Crash windows (ADR-0058)"}
  @api_de {"docs/de/integration/api-and-mcp.md", "### Crash-Fenster (ADR-0058)"}

  # User story (FR-54, ADR-0058 §9; the coverage rule):
  # As the agent that reads the API reference, in English or in German,
  # I want every key a crash route answers and every refusal it sends found
  # in the crash section,
  # so that I read a window and its lists without reading code, and know that
  # they are data, never advice.
  #
  # Acceptance criteria:
  # - Each key of the windows' read and of a list, slim and full, stands in
  #   the section as code, and each refusal word for word.
  # - So do the values and the status codes that not every answer carries.
  # - The section says that the answer is data, that days are calendar days,
  #   that the ranking needs no crash benchmark (F2), who is missing from the
  #   lists (survivorship), what the slim default leaves out (I45) and which
  #   profile deletes.
  test "the API references name every key and every refusal of the crash routes, EN and DE" do
    %{keys: %{old: key}} = crash_world!()
    manual_window!("Synthetic Window", -60, -45)
    rankings = "#{@crashes}/#{key}/rankings"

    with_benchmark = [
      api_data(@crashes),
      api_data(rankings, %{include_unanswered: true}),
      api_data(rankings, %{projection: "full"}),
      api_data(rankings, %{list: "rebounders", projection: "full"})
    ]

    # The name „Synthetic dip“ is left without its window.
    choose_crash_benchmark!(nil)
    keys = [api_data(@crashes) | with_benchmark] |> Enum.flat_map(&keys/1) |> Enum.uniq()

    # Every kind of row was read: a detected window, a manual one, a name
    # without a window, an entry's closes, a rebound, one without an answer.
    assert ~w(peak_close author for_current_benchmark stored_close days_back unanswered_entries) --
             keys == []

    refusals =
      Enum.map(
        [
          {"list", api_errors(rankings, %{list: "best"})},
          {"universe", api_errors(rankings, %{universe: "all"})},
          {"limit", api_errors(rankings, %{limit: 0})},
          {"include_unanswered", api_errors(rankings, %{include_unanswered: "yes"})},
          {"projection", api_errors(rankings, %{projection: "compact"})},
          {"trough", refused_window(%{start: "2020-03-02", trough: "2020-03-01"})},
          {"start", refused_window(%{start: "2999-01-01", trough: "2999-01-02"})}
        ],
        fn {field, errors} -> inspect(errors[field]) end
      )

    for {page, heading} <- [@api, @api_de] do
      named = page |> DocsHandbook.section!(heading) |> words_in_code()
      assert {page, keys -- named} == {page, []}
    end

    values =
      ~w(
        crash_benchmark_unavailable no_crash_benchmark no_benchmark_close peak_trough_v1
        calendar_days projection=full from_name name_has_window 201 401 404 422
      )
      |> Enum.map(&"`#{&1}`")

    {page, heading} = @api
    {page_de, heading_de} = @api_de

    DocsHandbook.states!([
      {page,
       under: heading,
       says:
         refusals ++
           values ++
           [
             "data, never advice",
             "calendar days",
             "The ranking is unchanged",
             "a security that failed and was removed is in no list",
             "slim by default",
             "byte for byte",
             "admin, in `full` only"
           ]},
      {page_de,
       under: heading_de,
       says:
         refusals ++
           values ++
           [
             "Daten, nie ein Rat",
             "Kalendertage",
             "Die Rangfolge bleibt dieselbe",
             "ein Wertpapier, das scheiterte und entfernt wurde, steht in keiner Liste",
             "standardmäßig schlank",
             "Byte für Byte",
             "Admin, nur in `full`"
           ]}
    ])
  end

  # User story (FR-54, ADR-0058 amendment F4):
  # As the operator who reads the handbook,
  # I want the Crashes section of Wealth › Risk described with the labels the
  # screen shows, in English and in German,
  # so that I find a control under the name I read.
  #
  # Acceptance criteria:
  # - Each label is bold and spelled as the screen spells it in that language.
  # - The section says when a window opens, where it starts, when it has
  #   recovered, how far a rebound is measured, when „View in holdings“ is
  #   missing, that privacy mode hides nothing here and that it is no advice,
  #   and links the API's section.
  # - It describes the comparison of the falls: its switches, what a cell
  #   without a figure says, what its count leaves out and does not say.
  # - The privacy mode's own section names the Crashes section.
  test "the handbook describes the Crashes section with the screen's labels, EN and DE" do
    labels = [
      "Crashes",
      {"crash", "Window"},
      {"crash", "List"},
      {"crash list", "Losers"},
      {"crash list", "Winners"},
      {"crash list", "Rebounders"},
      "Securities",
      {"crash universe", "In depot"},
      {"crash universe", "Whole catalogue"},
      {"crash", "in depot"},
      "View in holdings →",
      "Days to pre-crash close",
      "not yet",
      {"crash", "provisional"},
      {"crash kind", "manual"},
      {"crash kind", "detected"},
      "Crash windows",
      {"crash", "Change"},
      "Choose crash benchmark",
      "Add window",
      # The comparison of the falls (Sprint 44 D1).
      {"widget kind", "Dips compared"},
      {"dips", "Fell"},
      {"dips", "Recovered"},
      {"crash depth", "From 5%"},
      {"crash depth", "From 10%"},
      {"crash depth", "Dip"},
      "too young",
      "no EUR price",
      "Rename",
      "Delete name",
      "Make a manual window …"
    ]

    DocsHandbook.states!([
      {"docs/handbook/risk.md",
       under: "#### Crashes",
       says:
         Enum.map(labels, &label("en", &1)) ++
           [
             "10 % or more",
             "5 % or more",
             "A running fall is not counted",
             "says nothing about the next one",
             "`GET /api/v1/crashes/comparison`",
             "the last day at the high",
             "recovered",
             "three calendar months",
             "the first booking of this view",
             "**Privacy mode** changes nothing",
             "gives no advice",
             "integration/api-and-mcp.html#crash-windows-adr-0058"
           ]},
      {"docs/de/handbook/risk.md",
       under: "#### Crashes",
       says:
         Enum.map(labels, &label("de", &1)) ++
           [
             "10 % oder mehr",
             "5 % oder mehr",
             "Ein laufender Rückgang zählt nicht mit",
             "sagt nichts über den nächsten",
             "`GET /api/v1/crashes/comparison`",
             "letzten Tag am Hoch",
             "erholt",
             "drei Kalendermonate",
             "der ersten Buchung dieser Ansicht",
             "**Privatsphäre-Modus** ändert in diesem Abschnitt nichts",
             "gibt keinen Rat",
             "integration/api-and-mcp.html#crash-fenster-adr-0058"
           ]},
      {"docs/handbook/interface.md", under: "#### Privacy mode", says: ["Crashes section"]},
      {"docs/de/handbook/interface.md",
       under: "#### Privatsphäre-Modus", says: ["Abschnitt „Crashes“"]}
    ])
  end

  defp refused_window(dates) do
    :post
    |> api_request(@crashes, %{window: Map.put(dates, :name, "Synthetic Window")})
    |> json_response(422)
    |> Map.fetch!("errors")
  end

  defp keys(%{} = map), do: Map.keys(map) ++ Enum.flat_map(Map.values(map), &keys/1)
  defp keys(list) when is_list(list), do: Enum.flat_map(list, &keys/1)
  defp keys(_value), do: []

  # `{id, name}` names both.
  defp words_in_code(text) do
    for [_ticks, code] <- Regex.scan(~r/`([^`]+)`/, text),
        [word] <- Regex.scan(~r/\w+/, code),
        do: word
  end

  # A label as the screen spells it in `locale`, set in bold.
  defp label(locale, label) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      text =
        case label do
          {context, msgid} -> Gettext.pgettext(PortfolixirWeb.Gettext, context, msgid)
          msgid -> Gettext.gettext(PortfolixirWeb.Gettext, msgid)
        end

      "**#{String.trim_trailing(text, " →")}**"
    end)
  end
end
