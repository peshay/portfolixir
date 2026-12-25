defmodule Portfolixir.Invariants.ClockTodayTest do
  # E25 S6 (#891), G08: domain date checks used three clocks — UTC
  # (`Date.utc_today/0`), the BEAM's local zone (`Portfolixir.Clock`) and the
  # database session's zone (`CURRENT_DATE` in the policy-rule trigger) —
  # so "today" could differ between two checks of one write. Every "today"
  # default now reads `Portfolixir.Clock.today/0`, and the database session
  # takes the BEAM's zone on connect. This meta-test keeps the UTC day out of
  # the code, whichever call answers it; it reads the syntax tree, so a mention
  # in a doc string never counts. A chain keeps UTC days instead (ADR-0059 §5),
  # and a rule of its own here keeps the server's clock out of its reads.
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases
  alias Portfolixir.SourceValues

  # The one place UTC is the right day: the "changed since" presets are
  # compared with UTC timestamps, and an ISO date there means the start of
  # that UTC day (the API's `since=` contract).
  @allowed ["lib/portfolixir_web/components/changed_since.ex"]

  # User story:
  # As the operator of an instance east or west of UTC,
  # I want every "today" the product decides with to be the same day,
  # so that a check never accepts a date another check of the same write
  # refuses.
  #
  # Acceptance criteria:
  # - No module under lib/ calls `Date.utc_today/0`, or takes the day from the
  #   instant it reads off the clock, outside the allow-list. The day of a
  #   stored instant is not "today" and stands (a prediction's `made_on/1` is a
  #   UTC day by ADR-0055 §1).
  # - Every allow-listed file does so, so the list never outlives its reason.
  test "no code reads the calendar day in UTC outside the allow-list" do
    offenders =
      for path <- Path.wildcard("lib/**/*.ex"),
          path not in @allowed,
          line <- utc_days(LibSource.read!(path)) do
        "#{path}:#{line}"
      end

    assert offenders == [],
           "Read the calendar day through Portfolixir.Clock.today/0 (E25 S6, G08):\n" <>
             Enum.join(offenders, "\n")

    for path <- @allowed do
      assert utc_days(LibSource.read!(path)) != [],
             "#{path} no longer reads the day in UTC; remove it from the allow-list"
    end
  end

  # User story (ADR-0056 §8 and D6: an entry's `as_of` is the story's
  # publication day "on the instance's calendar"):
  # As the operator who keeps a story published late in the evening,
  # I want the news layer to read an instant's day where my instance runs,
  # so that the entry is not dated a day before I could read it.
  #
  # Acceptance criteria:
  # - No module of the news layer cuts a timestamp, stored in UTC, to its
  #   date; the day comes from `Portfolixir.Clock.local_date/1`, whose zone
  #   clock_test.exs holds. A run in UTC, as CI's, reads the same day either
  #   way, so the source is asked and not an entry.
  # - The day an entry is dated with, promotion.ex's one "as_of", is that
  #   call: a timestamp cut in any other way is none.
  test "the news layer reads no instant's day in UTC" do
    offenders =
      for path <- ["lib/portfolixir/news.ex" | Path.wildcard("lib/portfolixir/news/**/*.ex")],
          line <- utc_day_cuts(LibSource.read!(path)) do
        "#{path}:#{line}"
      end

    assert offenders == [],
           "Read an instant's day through Portfolixir.Clock.local_date/1 (ADR-0056 D6):\n" <>
             Enum.join(offenders, "\n")

    assert entry_days(LibSource.read!("lib/portfolixir/news/promotion.ex")) == [:local_date],
           "Date an entry with Portfolixir.Clock.local_date/1 (ADR-0056 D6)"

    assert utc_day_cuts("""
           defmodule A do
             @doc "DateTime.to_date/1"
             def x(at), do: DateTime.to_date(at)
             def y(at), do: at |> DateTime.to_naive() |> NaiveDateTime.to_date()
             def z(times), do: Enum.map(times, &DateTime.to_date/1)
             def w(at), do: Clock.local_date(at)
           end
           """) == [3, 4, 5]

    assert entry_days("""
           defmodule A do
             def x(at), do: %{"as_of" => Clock.local_date(at)}
             def y(at), do: %{"as_of" => at |> Clock.local_date()}
             def z(at), do: %{"as_of" => at |> to_string() |> String.slice(0, 10)}
           end
           """) == [:local_date, :local_date, :other]
  end

  test "the scan finds the day in UTC in each form, and no other day" do
    forms = [
      {"the call", "def x, do: Date.utc_today()"},
      {"a capture", "def x, do: &Date.utc_today/0"},
      {"a default", "def x(day \\\\ Date.utc_today()), do: day"},
      {"a default of a head without a body",
       "def x(day \\\\ Date.utc_today())\n  def x(day), do: day"},
      {"a private one's", "defp x(day \\\\ Date.utc_today())\n  defp x(day), do: day"},
      {"an attribute", "@since Date.utc_today()"},
      {"a schema field's default",
       ~s|schema "a" do\n    field :day, :date, default: Date.utc_today()\n  end|},
      {"a component attribute's default", "attr :day, Date, default: Date.utc_today()"},
      {"a macro", "defmacro x, do: quote(do: Date.utc_today())"},
      {"the instant's day", "def x, do: DateTime.to_date(DateTime.utc_now())"},
      {"piped", "def x, do: NaiveDateTime.utc_now() |> NaiveDateTime.to_date()"},
      {"shifted",
       ~s|def x, do: DateTime.now!("Etc/UTC") \|> DateTime.add(1) \|> DateTime.to_date()|},
      {"through a variable",
       "def x do\n    now = DateTime.utc_now()\n    if y(), do: DateTime.to_date(now)\n  end"},
      {"through a default", "def x(now \\\\ DateTime.utc_now()), do: DateTime.to_date(now)"},
      {"through a default of a head without a body",
       "def x(now \\\\ DateTime.utc_now())\n  def x(now), do: DateTime.to_date(now)"},
      {"through a helper",
       "def x, do: now() |> DateTime.to_date()\n  defp now, do: DateTime.utc_now()"},
      {"through a helper with such a default",
       "def x, do: DateTime.to_date(now())\n  defp now(at \\\\ DateTime.utc_now())\n  defp now(at), do: at"},
      {"the instant's day outside a function",
       "attr :day, Date, default: DateTime.to_date(DateTime.utc_now())"},
      {"its fields", "def x, do: DateTime.utc_now().year"},
      {"as text", ~s|def x, do: Calendar.strftime(DateTime.utc_now(), "%Y-%m-%d")|},
      {"Erlang's clock", "def x, do: :calendar.universal_time()"},
      {"in a template", ~s|def r(assigns), do: ~H"<i>{Date.utc_today()}</i>"|},
      {"the instant's day in a template",
       ~s|def r(assigns), do: ~H"<i>{Format.date(DateTime.to_date(DateTime.utc_now()))}</i>"|},
      {"piped in a template",
       ~s|def r(assigns), do: ~H"<i><%= DateTime.utc_now() \|> DateTime.to_date() %></i>"|}
    ]

    missed = for {form, code} <- forms, utc_days("defmodule A do\n  #{code}\nend") == [], do: form
    assert missed == []

    assert utc_days("defmodule A do\n\n  def x, do: Date.utc_today()\nend") == [3]

    others = [
      {"a mention", ~s|@doc "Date.utc_today/0"\n  def x, do: 1|},
      {"the host's day", "def x, do: Clock.today()"},
      {"a stored instant's day", "def x(%{made_at: at}), do: DateTime.to_date(at)"},
      {"the instant itself", "def x, do: DateTime.add(DateTime.utc_now(), -1, :day)"},
      {"the instant handed to a component",
       ~s|def r(assigns), do: ~H"<.age now={DateTime.utc_now()} day={DateTime.to_date(@at)} />"|}
    ]

    found = for {form, code} <- others, utc_days("defmodule A do\n  #{code}\nend") != [], do: form
    assert found == []
  end

  # The lines on which `source` cuts any instant to its day in UTC.
  defp utc_day_cuts(source) do
    for {{:., _, [{:__aliases__, _, [module]}, :to_date]}, meta, _args}
        when module in [:DateTime, :NaiveDateTime] <-
          source |> SourceAliases.resolve() |> LibSource.nodes(),
        do: meta[:line]
  end

  # For each "as_of" a map of `source` holds, whether the clock names its day.
  defp entry_days(source) do
    for {"as_of", value} <- source |> LibSource.parse!() |> LibSource.nodes(),
        do: day(LibSource.unpipe(value))
  end

  defp day({{:., _, [{:__aliases__, _, [:Clock]}, :local_date]}, _, [_instant]}), do: :local_date
  defp day(_other), do: :other

  # A HEEx template is a string to the parser; its expressions are scanned as
  # text.
  @in_template ~r/Date\.utc_today|to_date\([^{}]*utc_now\(|utc_now\(\)[^{}%]*(?:to_date|\.year|\.month|\.day)/

  # The lines on which `source` reads the calendar day in UTC.
  defp utc_days(source) do
    if source =~ ~r/utc_|universal|now!?\(/ do
      tree = source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)

      for {_name, head, body} = function <- LibSource.scopes(tree),
          node <- LibSource.nodes([head, body]),
          line <- utc_day(node, function, tree),
          uniq: true,
          do: line
    else
      []
    end
  end

  defp utc_day({{:., _, [{:__aliases__, _, [:Date]}, :utc_today]}, meta, _args}, _, _),
    do: [meta[:line]]

  defp utc_day({{:., _, [module, name]}, meta, _args}, _function, _tree)
       when module in [:calendar, :erlang] and name in [:universal_time, :universaltime],
       do: [meta[:line]]

  defp utc_day({{:., _, [{:__aliases__, _, _}, name]}, meta, [instant | _]}, function, tree)
       when name in [:to_date, :strftime],
       do: if(now?(instant, function, tree), do: [meta[:line]], else: [])

  defp utc_day({{:., _, [instant, field]}, meta, []}, function, tree)
       when field in [:year, :month, :day],
       do: if(now?(instant, function, tree), do: [meta[:line]], else: [])

  defp utc_day({:sigil_H, meta, [{:<<>>, _, parts}, _modifiers]}, _function, _tree) do
    for part <- parts, is_binary(part), part =~ @in_template, do: meta[:line]
  end

  defp utc_day(_node, _function, _tree), do: []

  # Whether an expression can come to the instant the clock shows, or to one
  # that calls of the date modules made of it.
  defp now?(expression, function, tree, depth \\ 4)
  defp now?(_expression, _function, _tree, 0), do: false

  defp now?(expression, function, tree, depth) do
    expression
    |> SourceValues.of(function, tree)
    |> Enum.any?(fn
      {{{:., _, [{:__aliases__, _, [module]}, name]}, _, arguments}, function}
      when module in [:DateTime, :NaiveDateTime] ->
        name in [:utc_now, :now, :now!] or
          Enum.any?(arguments, &now?(&1, function, tree, depth - 1))

      _other ->
        false
    end)
  end

  # User story (ADR-0059 §5):
  # As the operator whose server keeps the time of its own place,
  # I want a halving dated by the UTC day of its block,
  # so that the date is the one the chain states, wherever the server stands.
  #
  # Acceptance criteria:
  # - The chains' code asks the server's clock once, for the day of a run: no
  #   block's time and no end of the estimate goes through a zone.
  #
  # The source is read, not a run: a VM takes its zone when it starts, and on a
  # server in UTC a date moved to the server's day is the same date.
  test "no halving's date goes through the server's time zone" do
    reads =
      for path <- ["lib/portfolixir/chains.ex" | Path.wildcard("lib/portfolixir/chains/*.ex")],
          read <- zone_reads(LibSource.read!(path)),
          do: {path, read}

    assert reads == [{"lib/portfolixir/chains/reader.ex", "Portfolixir.Clock.local_date"}]
  end

  test "the scan finds a clock of the server however a chain's date is moved by it" do
    for {moved, read} <- [
          {"DateTime.from_unix!(unix) |> Clock.local_date()", "Portfolixir.Clock.local_date"},
          {"DateTime.shift_zone!(at, zone)", "DateTime.shift_zone!"},
          {"DateTime.now!(zone)", "DateTime.now!"},
          {"NaiveDateTime.local_now()", "NaiveDateTime.local_now"},
          {":calendar.universal_time_to_local_time(at)", ":calendar.universal_time_to_local_time"}
        ] do
      assert zone_reads("alias Portfolixir.Clock\ndef date(at), do: #{moved}") == [read]
    end

    assert zone_reads("def date(unix), do: unix |> DateTime.from_unix!() |> DateTime.to_date()") ==
             []
  end

  # The calls that read the server's clock or move a time into a zone.
  defp zone_reads(source) do
    for {{:., _, [module, name]}, _, _args} <-
          source |> SourceAliases.resolve() |> LibSource.nodes(),
        zoned?(module, name),
        do: "#{Macro.to_string(module)}.#{name}"
  end

  defp zoned?({:__aliases__, _, [:Portfolixir, :Clock]}, _name), do: true

  defp zoned?({:__aliases__, _, [:DateTime]}, name),
    do: name in [:now, :now!, :shift_zone, :shift_zone!]

  defp zoned?({:__aliases__, _, [:NaiveDateTime]}, name), do: name == :local_now
  defp zoned?(module, _name), do: module == :calendar
end
