defmodule PortfolixirWeb.PageHelpers do
  @moduledoc """
  Opens a page and reads what it shows.

  A *source* is a LiveView, an `element/2`, an HTML string or parsed nodes.
  """
  import ExUnit.Assertions, only: [flunk: 1]
  import Phoenix.ConnTest, only: [get: 2]
  import Phoenix.LiveViewTest

  alias Phoenix.LiveView.Channel
  alias Phoenix.LiveViewTest.Element
  alias Phoenix.LiveViewTest.View
  alias PortfolixirWeb.Format

  @endpoint PortfolixirWeb.Endpoint

  # How long all of a page's reads may take together; `settle/1` returns as
  # soon as the last has landed, so this bounds a stuck page only.
  @settle_timeout 30_000

  @type source :: View.t() | Element.t() | String.t() | Floki.html_tree() | Floki.html_node()

  @doc "Opens `path` and answers the LiveView once its reads have landed."
  @spec open(Plug.Conn.t(), String.t()) :: View.t()
  def open(conn, path) do
    {:ok, view, _html} = live(conn, path)
    settle(view)
  end

  @doc """
  Waits until no read of `view` runs any more, also none that a landed read
  started, and answers `view`.
  """
  @spec settle(View.t()) :: View.t()
  def settle(view), do: settle(view, System.monotonic_time(:millisecond) + @settle_timeout)

  defp settle(view, deadline) do
    render_async(view, max(deadline - System.monotonic_time(:millisecond), 0))

    case Channel.async_pids(view.pid) do
      {:ok, []} -> view
      {:ok, _running} -> settle(view, deadline)
    end
  end

  @doc "Clicks the element of `view` that matches `selector`, and `label` where one is given; answers the page."
  @spec click(View.t(), String.t(), String.t() | Regex.t() | nil) :: String.t()
  def click(view, selector, label \\ nil),
    do: view |> element(selector, label) |> render_click()

  @doc "What `fun` answers in German, for a component drawn without a page."
  @spec in_german((-> result)) :: result when result: term()
  def in_german(fun) when is_function(fun, 0),
    do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fun)

  @doc "The parsed nodes of `source`."
  @spec document(source()) :: Floki.html_tree()
  def document(%View{} = view), do: view |> render() |> Floki.parse_document!()
  def document(%Element{} = element), do: element |> render() |> Floki.parse_fragment!()
  def document(html) when is_binary(html), do: Floki.parse_document!(html)
  def document(nodes), do: List.wrap(nodes)

  @doc "The one node of `source` that matches `selector`; none or several fail the test."
  @spec node!(source(), String.t()) :: Floki.html_node()
  def node!(source, selector) do
    case source |> document() |> Floki.find(selector) do
      [node] -> node
      nodes -> flunk("expected one node for #{selector}, got #{length(nodes)}")
    end
  end

  @doc """
  The text of `source`, or of its one node that matches `selector`, on one
  line. Neighbouring elements stand a space apart; `sep: ""` joins them as
  inline text reads. A no-break space stays one.
  """
  @spec text(source()) :: String.t()
  @spec text(source(), String.t() | keyword()) :: String.t()
  @spec text(source(), String.t(), keyword()) :: String.t()
  def text(source), do: text(source, [])

  def text(source, selector) when is_binary(selector), do: text(source, selector, [])

  def text(source, opts) when is_list(opts) do
    [sep: sep] = Keyword.validate!(opts, sep: " ")
    source |> document() |> Floki.text(sep: sep) |> squish()
  end

  def text(source, selector, opts), do: source |> node!(selector) |> text(opts)

  @doc "The text of every node of `source` that matches `selector`, read as `text/2` does."
  @spec texts(source(), String.t(), keyword()) :: [String.t()]
  def texts(source, selector, opts \\ []),
    do: source |> document() |> Floki.find(selector) |> Enum.map(&text(&1, opts))

  @doc """
  The text of the one node of `source` that matches `selector`, its amounts to
  the cent as a screen reader has them: without the whole amounts the eye reads.
  """
  @spec exact(source(), String.t()) :: String.t()
  def exact(source, selector),
    do: [node!(source, selector)] |> Floki.filter_out(".whole-amount__brief") |> text()

  @doc """
  The text of every node of `source` that matches `selector`, as a screen
  reader reads it: without what the markup hides from one. An overview's amount
  (`PortfolixirWeb.Dashboard.Figures.whole_amount/1`) reads to the cent, once.
  """
  @spec heard(source(), String.t()) :: [String.t()]
  def heard(source, selector) do
    source
    |> document()
    |> Floki.find(selector)
    |> Enum.map(&(&1 |> List.wrap() |> Floki.filter_out("[aria-hidden='true']") |> text()))
  end

  @doc "`text` with every run of white space but a no-break space folded to one space."
  @spec squish(String.t()) :: String.t()
  def squish(text), do: text |> String.split() |> Enum.join(" ")

  @doc "The lines a `<br>` ends within the one node of `source` that matches `selector`."
  @spec lines(source(), String.t()) :: [String.t()]
  def lines(source, selector) do
    source
    |> node!(selector)
    |> Floki.raw_html()
    |> String.split(~r{<br\s*/?>})
    |> Enum.map(&text(&1, sep: ""))
  end

  @doc "The value of `name` on the one node of `source` that matches `selector`, or `nil`."
  @spec attribute(source(), String.t(), String.t()) :: String.t() | nil
  def attribute(source, selector, name),
    do: source |> node!(selector) |> Floki.attribute(name) |> List.first()

  @doc "The classes of the one node of `source` that matches `selector`."
  @spec classes(source(), String.t()) :: [String.t()]
  def classes(source, selector),
    do: source |> attribute(selector, "class") |> to_string() |> String.split()

  @doc """
  The named cells of `row`, a table's row that a narrow tile draws as pairs:
  each one's name (`data-label`) and its text.
  """
  @spec pairs(source()) :: [{String.t(), String.t()}]
  def pairs(row) do
    for cell <- row |> document() |> Floki.find("td[data-label]"),
        [name] = Floki.attribute(cell, "data-label"),
        do: {name, text(cell)}
  end

  @doc """
  The entries of the lists `Figures.entries/1` draws in `source`, or in what
  `within` selects of it: each one's name and its figures by name, those of
  its detail among them, an amount to the cent as a screen reader has it.
  """
  @spec entries(source(), String.t()) :: [{String.t(), %{String.t() => String.t()}}]
  def entries(source, within \\ "") do
    for entry <- source |> document() |> Floki.find(within <> " tr[data-role='entry']") do
      entry = Floki.filter_out([entry], ".whole-amount__brief")
      [name | _drawn_otherwise] = texts(entry, ".entries__name")
      facts = Enum.zip(texts(entry, ".figure-facts dt"), texts(entry, ".figure-facts dd"))
      {name, Map.new(pairs(entry) ++ facts)}
    end
  end

  @doc """
  What stands free on a page: every paragraph of its `main` outside a form, a
  disclosure (an ⓘ is one) and a note, whatever its class. A paragraph is named
  by its `data-role`, one that has none by its text.
  """
  @spec free_paragraphs(source()) :: [String.t()]
  def free_paragraphs(source) do
    source
    |> document()
    |> Floki.filter_out("form, details, .data-note")
    |> Floki.find("main p")
    |> Enum.map(&(attribute(&1, "p", "data-role") || text(&1)))
  end

  @doc """
  What a reader can set off inside `source`: each kind of control and of
  element with an event, once, as `{tag, what it sends or opens}`, for example
  `{"button", ["click:sync_rates", "button"]}`.
  """
  @spec controls(source()) :: [{String.t(), [String.t()]}]
  def controls(source) do
    for {tag, attributes, _children} <- source |> document() |> Floki.find("*"),
        events = for({"phx-" <> name, event} <- attributes, acting?(name), do: "#{name}:#{event}"),
        targets = for({name, to} <- attributes, name in ~w(href action type), do: to),
        tag in ~w(a button form input select textarea option object iframe) or events != [],
        uniq: true,
        do: {tag, events ++ targets}
  end

  # `phx-value-*` says what an event carries, not that there is one.
  defp acting?(name), do: not String.starts_with?(name, "value-")

  @doc """
  What the pointer reads on the one chart of `source`, or of what `within`
  selects in it: the JSON of its `script[data-chart-payload]`, decoded.
  """
  @spec chart_payload(source(), String.t()) :: map()
  def chart_payload(source, within \\ "") do
    {"script", _attributes, json} = node!(source, within <> " script[data-chart-payload]")
    json |> Enum.join() |> Jason.decode!()
  end

  @doc "The vertices the `d` of a chart's path names, as `{x, y}`."
  @spec path_points(String.t()) :: [{float(), float()}]
  def path_points(d) do
    for [_vertex, x, y] <- Regex.scan(~r/[ML]\s*(-?[\d.]+),(-?[\d.]+)/, d),
        do: {String.to_float(x), String.to_float(y)}
  end

  @doc "An amount the API answers (`\"1234.5\"`), as a page writes it, without its currency."
  @spec money(String.t()) :: String.t()
  def money(amount), do: Format.money(Decimal.new(amount))

  @doc "`figure` with the minus `Format` writes in place of its hyphen."
  @spec minus(String.t()) :: String.t()
  def minus(figure) do
    [minus, _one] = Decimal.new(-1) |> Format.signed_decimal(0) |> String.split("1")
    String.replace(figure, "-", minus)
  end

  @doc "A return the API answers (`\"0.084\"`), as a page writes it: with its sign and „%“."
  @spec signed_percent(String.t()) :: String.t()
  def signed_percent(fraction), do: Format.signed_percentage(Decimal.new(fraction))

  @doc """
  What the fields of `form` hold, by the last part of their name (`"kind"` for
  `note[kind]`), as a browser shows and sends them: a select without a chosen
  option holds its first, a check box is `true` or `false`. Hidden fields are
  left out.
  """
  @spec form_values(source(), String.t()) :: %{String.t() => String.t() | boolean()}
  def form_values(source, form) do
    fields = "input[name]:not([type='hidden']), select[name], textarea[name]"

    for field <- source |> node!(form) |> Floki.find(fields), into: %{} do
      [name] = Floki.attribute(field, "name")
      {name |> String.split("[") |> List.last() |> String.trim_trailing("]"), held(field)}
    end
  end

  defp held({"select", _attributes, _options} = select) do
    options = Floki.find(select, "option[selected]") ++ Floki.find(select, "option")
    options |> Floki.attribute("value") |> List.first("")
  end

  defp held({"textarea", _attributes, text}), do: text |> Floki.text() |> String.trim()

  defp held({"input", _attributes, _children} = input) do
    if Floki.attribute(input, "type") == ["checkbox"],
      do: Floki.attribute(input, "checked") != [],
      else: input |> Floki.attribute("value") |> List.first("")
  end

  @doc "The points of each line of `class` a chart in `source` draws, as `{x, y}`."
  @spec chart_lines(source(), String.t()) :: [[{float(), float()}]]
  def chart_lines(source, class) do
    for points <- source |> document() |> Floki.attribute("polyline.#{class}", "points") do
      for point <- String.split(points) do
        [x, y] = String.split(point, ",")
        {String.to_float(x), String.to_float(y)}
      end
    end
  end
end
