defmodule Portfolixir.Invariants.TooltipDomConstructionTest do
  # Issue #770: the client builds a tooltip, and everything else it draws,
  # through the DOM API (createElement / textContent), never by handing the
  # browser a string to parse as HTML. A category's name or a research note's
  # headline is stored text: parsed, it could bring an element or a style of
  # its own into the page, which the script policy does not stop.
  use ExUnit.Case, async: true

  # Every way a script, or an `srcdoc`, hands a string to the HTML parser.
  # The client uses none of them, so the name alone is refused, whatever
  # stands beside it.
  @sinks ~r/\b(?:innerHTML|outerHTML|insertAdjacentHTML|insertHTML|createContextualFragment|DOMParser|parseFromString|parseHTML(?:Unsafe)?|setHTML(?:Unsafe)?|srcdoc|document\s*(?:\.\s*|\[\s*["'`])write(?:ln)?)\b/

  # The web layer, with the scripts its layouts and components hold, and each
  # script, page and drawing under priv/, from where the endpoint serves them.
  @client [
    "lib/portfolixir_web.ex",
    "lib/portfolixir_web/**/*.{ex,heex,eex,js}",
    "priv/**/*.{js,mjs,cjs,html,svg}"
  ]

  # User story:
  # As the operator,
  # I want no server-sent value parsed as HTML in the browser,
  # so that neither a stored name of today nor a field added tomorrow can
  # change the page that shows it.
  #
  # Acceptance criteria:
  # - No module of the web layer and no script the app serves names a function
  #   or a property that parses a string as HTML.
  test "no script of the client parses a string as HTML" do
    files = Enum.flat_map(@client, &Path.wildcard/1)

    for read <- ~w(lib/portfolixir_web/layout_view.ex priv/static/theme-boot.js),
        do: assert(read in files)

    found = for file <- files, sink <- sinks(File.read!(file)), do: "#{file}: #{sink}"

    assert found == [],
           "the client parses a string as HTML; build the nodes with createElement and " <>
             "textContent:\n" <> Enum.join(found, "\n")
  end

  test "each way of parsing a string as HTML is refused" do
    refused = [
      ~s|tooltip.innerHTML = "<b>" + label + "</b>";|,
      ~s|tooltip.innerHTML += "<div>" + point.label + "</div>";|,
      ~s|tooltip["innerHTML"] = label;|,
      ~s|Object.assign(tooltip, { innerHTML: label });|,
      ~s|row.outerHTML = "<tr><td>" + name + "</td></tr>";|,
      ~s|tooltip.insertAdjacentHTML("beforeend", "<div>" + headline + "</div>");|,
      ~s|document.execCommand("insertHTML", false, name);|,
      ~s|document.write("<p>" + name + "</p>");|,
      ~s|document.writeln(name);|,
      ~s|document["write"](name);|,
      ~s|node.append(document.createRange().createContextualFragment(headline));|,
      ~s|var page = new DOMParser().parseFromString(headline, "text/html");|,
      ~s|tooltip.setHTML(headline);|,
      ~s|tooltip.setHTMLUnsafe(headline);|,
      ~s|var page = Document.parseHTMLUnsafe(headline);|,
      ~s|<iframe srcdoc={@headline}></iframe>|,
      ~s|frame.srcdoc = headline;|
    ]

    for source <- refused, do: assert(sinks(source) != [], "not refused: #{source}")

    built = """
    var node = document.createElement("div");
    node.textContent = String(headline);
    tooltip.appendChild(node);
    tooltip.insertAdjacentElement("beforeend", document.createTextNode(name));
    navigator.clipboard.write(items);
    """

    assert sinks(built) == []
  end

  defp sinks(source), do: @sinks |> Regex.scan(source) |> List.flatten()
end
