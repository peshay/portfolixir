defmodule Portfolixir.Invariants.ScopeB6IntakeFormatsTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Imports
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases
  alias PortfolixirWeb.LiveSource

  # NFR-9 backstop B6 (Sprint 16 Lane N, #885). The gate it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:gated.document_intake
  #
  # User story:
  # As the operator whose import takes Portfolio Performance CSV and JSON
  # exports only,
  # I want a meta-test that fails when any intake path would accept PP XML or
  # the binary `.portfolio` workspace — whatever the file is called,
  # so that FR-5's gated XML intake cannot open through a renamed file, a new
  # upload, a body parser or a decoder dependency before its ADR and the
  # AGENTS.md amendment exist.
  #
  # Acceptance criteria:
  # - The importer rejects synthetic PP XML and binary workspace bodies (zip,
  #   protobuf and encrypted signatures) under every filename, including
  #   `.csv` and `.json`: rejection is by content, not only by extension. The
  #   real CSV and JSON fixtures still parse, so the rejections are not vacuous.
  # - The Imports page refuses an `.xml` or `.portfolio` upload outright, and a
  #   workspace body smuggled in under an accepted name reaches no preview.
  # - Every LiveView upload in lib/ accepts only CSV and JSON, whatever name the
  #   page calls `allow_upload` by, except the Manage-logo dialog's image upload (security review
  #   2026-10-12, H38), which accepts only PNG, JPEG and WebP: an image is no
  #   document, and a list that mixes in any other format fails.
  # - No module takes a raw multipart upload (`Plug.Upload`, a part read off the
  #   connection), and every body parser of lib/, the endpoint's or a router
  #   pipeline's, reads a form or JSON alone: with no multipart parser no
  #   uploaded file reaches a controller.
  # - Nothing in lib/ names an XML decoder or takes a zip, gzip or tar apart,
  #   called directly or handed on as a value — except the news feed parser
  #   (ADR-0056 A1, Sprint 27 N1), which may use Saxy's SAX mode and nothing
  #   else, in its one file: a feed is fetched from a registered URL, never
  #   uploaded, and the parser is not reachable from the import.
  # - No route, MCP tool, LiveView event or module is named for XML.
  # - Each static matcher catches a synthetic violation.

  @fixtures "test/support/fixtures/portfolio_performance"

  # Synthetic, invented content: an example client with one made-up security.
  @pp_xml """
  <?xml version="1.0" encoding="UTF-8"?>
  <client>
    <version>66</version>
    <baseCurrency>EUR</baseCurrency>
    <securities>
      <security>
        <uuid>00000000-0000-0000-0000-000000000001</uuid>
        <name>Example Equity</name>
        <currencyCode>EUR</currencyCode>
        <isin>XX0000000001</isin>
      </security>
    </securities>
  </client>
  """

  # Workspace signatures: a zipped XML workspace, the protobuf workspace, the
  # password-encrypted workspace. Each is followed by filler bytes.
  @workspaces %{
    zip: <<"PK", 3, 4, 20, 0, 0, 0, 8, 0>> <> :binary.copy(<<0x5A>>, 48),
    protobuf: <<"PPPBV1", 10, 3, "EUR", 18, 0>> <> :binary.copy(<<0x01>>, 32),
    encrypted: <<"PORTFOLIO", 1>> <> :binary.copy(<<0xA5>>, 48)
  }

  @filenames [
    nil,
    "export.xml",
    "export.portfolio",
    "export.xml.zip",
    "export.csv",
    "export.json"
  ]

  @accepted_upload ~w(.csv .json application/json text/csv text/plain)
  # The manual logo's upload (H38): image formats only, never mixed with a
  # document format, and on that one upload alone — another image upload (a
  # screenshot intake for extraction, say) is gated and fails here.
  # LogoStore.upload_accept/0 must equal this list
  # (test/portfolixir_web/live/securities_logo_upload_test.exs).
  @accepted_image_upload ~w(.jpeg .jpg .png .webp)
  @image_upload_owner {"lib/portfolixir_web/live/securities_live.ex", :logo}
  # No `:multipart`: without that parser no uploaded file arrives. A route that
  # takes one (ADR-0021's PDF intake) changes this list with its story.
  @allowed_parsers [:urlencoded, :json]

  # Decoders whose presence in lib/ would be the first line of an XML or
  # workspace intake: Erlang modules, each with the functions that only write
  # such a file and read none, and Elixir modules by any segment of their name.
  @decoders %{
    xmerl: [],
    xmerl_scan: [],
    xmerl_sax_parser: [],
    xmerl_xpath: [],
    zip: ~w(create zip)a,
    zlib: ~w(open close compress zip gzip deflate deflateInit deflateEnd deflateReset)a,
    erl_tar: ~w(add close create)a
  }
  @erlang_decoders Map.keys(@decoders)
  @decoder_aliases ~w(SweetXml Saxy XmlBuilder Protobuf Protox Unzip Zstream Meeseeks Erlsom)a

  # The one file that may name a decoder, the modules it may name (Saxy's SAX
  # mode and not its tree), and why.
  @decoder_exemptions %{
    "lib/portfolixir/news/parser.ex" => %{
      modules: ["Saxy", "Saxy.Handler", "Saxy.ParseError"],
      adr: "ADR-0056",
      reason:
        "the news feed parser reads RSS 2.0 and Atom 1.0 from a registered feed URL " <>
          "(ADR-0056 A1); it is not a document intake and the import never reaches it"
    }
  }

  describe "the importer" do
    test "rejects PP XML and binary workspaces by content, whatever the filename" do
      bodies =
        Map.merge(@workspaces, %{
          xml: @pp_xml,
          xml_without_prolog: "<client><version>66</version></client>",
          xml_with_bom: <<0xEF, 0xBB, 0xBF>> <> @pp_xml
        })

      accepted =
        for {kind, body} <- bodies,
            filename <- @filenames,
            match?({:ok, _}, Imports.parse_portfolio_performance(body, filename: filename)),
            do: {kind, filename}

      assert accepted == [],
             "PP XML or a binary workspace was accepted (FR-5 is gated, NFR-9 B6): " <>
               inspect(accepted)
    end

    test "still parses the CSV and JSON exports it is for (positive control)" do
      for file <- ["sample.csv", "sample.json"], filename <- [file, nil] do
        body = File.read!(Path.join(@fixtures, file))

        assert {:ok, _preview} = Imports.parse_portfolio_performance(body, filename: filename),
               "#{file} (filename #{inspect(filename)}) no longer parses"
      end
    end
  end

  describe "the Imports page" do
    test "refuses an .xml or .portfolio upload outright", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/imports")

      for {name, content, type} <- [
            {"export.xml", @pp_xml, "application/xml"},
            {"export.portfolio", @workspaces.protobuf, "application/octet-stream"}
          ] do
        upload =
          file_input(view, "#pp-import-form", :pp_file, [
            %{name: name, content: content, type: type, last_modified: 1_700_000_000_000}
          ])

        assert {:error, [[_ref, :not_accepted]]} = render_upload(upload, name)
      end

      refute has_element?(view, "form#pp-import-apply")
    end

    test "a workspace smuggled in under an accepted name reaches no preview", %{conn: conn} do
      for {name, content, type} <- [
            {"export.xml", @pp_xml, "text/plain"},
            {"export.csv", @workspaces.zip, "text/csv"},
            {"export.json", @pp_xml, "application/json"}
          ] do
        {:ok, view, _html} = live(conn, "/imports")

        view
        |> file_input("#pp-import-form", :pp_file, [
          %{name: name, content: content, type: type, last_modified: 1_700_000_000_000}
        ])
        |> render_upload(name)

        assert has_element?(view, "p.alert-error[role=alert]"), "#{name} showed no refusal"
        refute has_element?(view, "form#pp-import-apply"), "#{name} reached a preview"
      end
    end
  end

  describe "the intake surface" do
    test "every LiveView upload accepts only CSV and JSON, or only the logo's image formats" do
      uploads = Enum.flat_map(lib_sources(), &upload_accepts(LibSource.read!(&1), &1))

      assert uploads != [], "the upload scan found no allow_upload call"

      offenders = Enum.reject(uploads, &allowed_upload?/1)

      assert offenders == [],
             "Uploads accepting more than CSV/JSON or the logo's images (NFR-9 B6): " <>
               inspect(offenders)
    end

    test "no raw upload, no XML or workspace decoder" do
      offenders = Enum.flat_map(lib_sources(), &intake_violations(LibSource.read!(&1), &1))

      assert offenders == [],
             "An XML or workspace intake path (NFR-9 B6):\n" <> Enum.join(offenders, "\n")
    end

    test "every body parser reads a form or JSON alone" do
      parsers = Enum.flat_map(lib_sources(), &body_parsers(LibSource.read!(&1), &1))

      assert {"lib/portfolixir_web/endpoint.ex", :json} in parsers,
             "the scan did not see the endpoint's Plug.Parsers"

      assert refused_parsers(parsers) == [],
             "A body parser past a form and JSON (NFR-9 B6): #{inspect(refused_parsers(parsers))}"
    end

    test "no route, MCP tool, LiveView event or module is named for XML" do
      routes = for r <- PortfolixirWeb.Router.__routes__(), do: "#{r.verb} #{r.path}"

      tools =
        ~r/tool\(\s*"(portfolixir\.[a-z0-9_.]+)"/
        |> Regex.scan(File.read!("mcp-server/src/tools.ts"))
        |> Enum.map(fn [_, name] -> name end)

      events =
        Enum.flat_map(web_sources(), &LiveSource.event_names(LibSource.read!(&1)).names)

      {:ok, modules} = :application.get_key(:portfolixir, :modules)

      names = routes ++ tools ++ events ++ Enum.map(modules, &inspect/1)

      assert length(names) > 100, "the name scan found too few names"
      assert Enum.filter(names, &xml_name?/1) == []
    end
  end

  describe "the matchers (self-test: a clean tree cannot pass vacuously)" do
    test "a synthetic upload accepting XML, a workspace or anything is caught" do
      source = """
      defmodule PortfolixirWeb.SyntheticLive do
        def mount(_params, _session, socket) do
          socket
          |> allow_upload(:a, accept: ~w(.csv .xml))
          |> allow_upload(:b, accept: :any)
          |> allow_upload(:c, accept: [".portfolio"])
          |> allow_upload(:d, accept: ~w(.json))
          |> Phoenix.LiveView.allow_upload(:f, accept: ~w(.portfolio))
          |> then(&{:ok, allow_upload(&1, :e, accept: ~w(application/zip))})
          |> allow_upload(:g, accept: ~w(.png .webp))
          |> allow_upload(:h, accept: ~w(.png .xml))
          |> allow_upload(:i, accept: ~w(.png .csv))
          |> allow_upload(:j, accept: LogoStore.upload_accept())
          |> allow_upload(:logo, accept: ~w(.png .jpg))
          |> LiveView.allow_upload(:k, accept: ~w(.xml))
          |> then(&LV.allow_upload(&1, :l, accept: :any))
        end
      end
      """

      accepts = upload_accepts(source, "synthetic.ex")

      assert length(accepts) == 13

      rejected = fn uploads ->
        uploads
        |> Enum.reject(&allowed_upload?/1)
        |> Enum.map(fn {_where, {_path, name}, _accept} -> name end)
        |> Enum.sort()
      end

      # The image list passes only on the logo dialog's own upload: under
      # another name, or under the logo's name in another file, it fails.
      assert rejected.(accepts) ==
               Enum.sort([:a, :b, :c, :e, :f, :g, :h, :i, :j, :k, :l, :logo])

      # Handed on by name, an upload's formats cannot be read, so it fails.
      for handed <- [
            "apply(Phoenix.LiveView, :allow_upload, [socket, :m, [accept: :any]])",
            "Enum.reduce(names, socket, &allow_upload/3)"
          ] do
        assert [{_where, _owner, :computed}] =
                 upload_accepts("def mount(socket), do: #{handed}", "synthetic.ex")
      end

      logo_page = "lib/portfolixir_web/live/securities_live.ex"

      same_page =
        upload_accepts(
          """
          defmodule PortfolixirWeb.SyntheticSecuritiesLive do
            def mount(_params, _session, socket) do
              socket
              |> allow_upload(:logo, accept: ~w(.jpeg .jpg .png .webp))
              |> allow_upload(:screenshot, accept: ~w(.png .jpg))
              |> allow_upload(:logo_xml, accept: ~w(.png .xml))
            end
          end
          """,
          logo_page
        )

      assert rejected.(same_page) == Enum.sort([:logo_xml, :screenshot])
    end

    test "a synthetic multipart intake and synthetic decoders are caught" do
      source = """
      defmodule PortfolixirWeb.SyntheticUploadController do
        def create(conn, %{"file" => %Plug.Upload{path: path}}) do
          {:ok, [xml]} = :zip.unzip(File.read!(path), [:memory])
          {doc, _} = :xmerl_scan.string(String.to_charlist(elem(xml, 1)))
          SweetXml.xpath(doc, ~x"//client")
        end

        def backup(files), do: :zip.create(~c"backup.zip", files, [:memory])
      end
      """

      offenders = intake_violations(source, "synthetic.ex")

      assert length(offenders) == 4, Enum.join(offenders, "\n")
      refute Enum.any?(offenders, &(&1 =~ ":zip.create"))
    end

    test "a decoder is found by any part of its name, renamed or handed on" do
      for body <- [
            "Saxy.SimpleForm.parse_string(body)",
            "Saxy.Partial.parse(body)",
            "Tree.parse_string(body)",
            "SweetXml.parse(body)",
            "Protobuf.Decoder.decode(body, Workspace)",
            "apply(:xmerl_scan, :string, [body])",
            "Enum.map([body], &:zlib.gunzip/1)",
            "reader(:zip).unzip(body)",
            ":erl_tar.extract({:binary, body}, [:memory])",
            "Plug.Conn.read_part_body(conn, [])"
          ] do
        source = """
        defmodule Portfolixir.Imports.Synthetic do
          alias Saxy.SimpleForm, as: Tree
          def read(conn, body), do: {conn, #{body}}
        end
        """

        assert [_one] = intake_violations(source, "synthetic.ex"), body
      end

      for body <- [":zlib.gzip(body)", ":zip.create(~c\"a.zip\", body)", "Jason.decode(body)"] do
        source = "defmodule A do\n  def write(body), do: #{body}\nend"
        assert intake_violations(source, "synthetic.ex") == [], body
      end
    end

    test "the news parser's exemption covers Saxy's SAX mode in its one file, nothing more" do
      saxy =
        "defmodule Synthetic do\n  def go(b), do: Saxy.parse_string(b, __MODULE__, nil)\nend\n"

      tree = "defmodule Synthetic do\n  def go(b), do: Saxy.SimpleForm.parse_string(b)\nend\n"
      sweet = "defmodule Synthetic do\n  def go(b), do: SweetXml.parse(b)\nend\n"
      xmerl = "defmodule Synthetic do\n  def go(b), do: :xmerl_scan.string(b)\nend\n"

      assert intake_violations(saxy, "lib/portfolixir/news/parser.ex") == []
      assert [_saxy_elsewhere] = intake_violations(saxy, "lib/portfolixir/imports/synthetic.ex")
      assert [_sweet_in_news] = intake_violations(sweet, "lib/portfolixir/news/parser.ex")
      assert [_tree_in_news] = intake_violations(tree, "lib/portfolixir/news/parser.ex")
      assert [_xmerl_in_news] = intake_violations(xmerl, "lib/portfolixir/news/parser.ex")

      for {path, exemption} <- @decoder_exemptions do
        assert File.exists?(path), "stale decoder exemption: #{path}"

        named =
          for module <- SourceAliases.references(File.read!(path)), do: Enum.join(module, ".")

        assert exemption.modules -- named == [], "stale decoder exemption: #{path}"

        assert exemption.adr =~ ~r/^ADR-\d{4}$/ and String.length(exemption.reason) > 20
      end
    end

    test "a body parser past a form and JSON is caught wherever it is plugged" do
      endpoint = """
      defmodule PortfolixirWeb.SyntheticEndpoint do
        plug(Plug.Parsers, parsers: [:json, PortfolixirWeb.XmlParser], pass: ["*/*"])
      end
      """

      assert endpoint |> body_parsers("endpoint.ex") |> refused_parsers() ==
               [{"endpoint.ex", "PortfolixirWeb.XmlParser"}]

      for {plugged, refused} <- [
            {"plug Plug.Parsers, parsers: [:urlencoded, :multipart]", :multipart},
            {"plug Parsers, parsers: [:json, {:multipart, length: 1_000}]", :multipart},
            {"plug Plug.Parsers, @parsing", :computed},
            {"plug Plug.Parsers, parsers: parsers()", :computed},
            {"plug :body, Plug.Parsers.init(parsers: [:json])", :computed},
            {"forward \"/files\", Plug.Parsers, parsers: [:json]", :computed},
            {"plug :file, Plug.Parsers.MULTIPART", :multipart}
          ] do
        router = """
        defmodule PortfolixirWeb.SyntheticRouter do
          alias Plug.Parsers

          pipeline :upload do
            plug :require_token
            #{plugged}
          end
        end
        """

        assert router |> body_parsers("router.ex") |> refused_parsers() ==
                 [{"router.ex", refused}],
               plugged
      end
    end

    test "names for XML are caught, innocent neighbours are not" do
      assert xml_name?("POST /api/v1/imports/xml")
      assert xml_name?("Portfolixir.Imports.PortfolioPerformance.XmlParser")
      assert xml_name?("Portfolixir.Imports.PortfolioPerformance.XMLParser")
      assert xml_name?("Portfolixir.Imports.PPXMLImport")
      assert xml_name?("portfolixir.imports.parse_xml")
      refute xml_name?("Portfolixir.Fx.RateSync.Ecb")
      refute xml_name?("PortfolixirWeb.SessionHTML")
      refute xml_name?("portfolixir.imports.preview")
    end
  end

  # --- matchers ------------------------------------------------------------

  # CSV and JSON on any upload; the image formats on the logo dialog's alone.
  defp allowed_upload?({_where, owner, accept}) when is_list(accept) and accept != [] do
    only?(accept, @accepted_upload) or
      (owner == @image_upload_owner and only?(accept, @accepted_image_upload))
  end

  defp allowed_upload?(_upload), do: false

  defp only?(accept, formats), do: Enum.all?(accept, &(&1 in formats))

  # `[{"path:line", {path, name}, accept}]` for every `allow_upload/2,3` call,
  # piped or not, imported or called on a module of any name; `name` is the
  # upload's name atom (`:computed` when the scan cannot read it). `accept` is
  # the literal list, `:any`, or `:computed` when the scan cannot read it (which
  # fails: an upload's formats must be visible), as in a capture or an `apply`.
  defp upload_accepts(source, path) do
    if source =~ "allow_upload" do
      {_ast, found} =
        source
        |> LibSource.parse!()
        |> Macro.prewalk([], fn
          {:import, _, _}, acc ->
            {:import, acc}

          {:allow_upload, meta, args}, acc when is_list(args) and args != [] ->
            {args, acc ++ [upload_entry(path, meta, args)]}

          {{:., _, [_module, :allow_upload]}, meta, [_ | _] = args}, acc ->
            {args, acc ++ [upload_entry(path, meta, args)]}

          {{:., _, [_module, :allow_upload]}, meta, []}, acc ->
            {:captured, acc ++ [{"#{path}:#{meta[:line]}", {path, :computed}, :computed}]}

          {:allow_upload, meta, _context}, acc ->
            {:captured, acc ++ [{"#{path}:#{meta[:line]}", {path, :computed}, :computed}]}

          :allow_upload, acc ->
            {:handed, acc ++ [{path, {path, :computed}, :computed}]}

          node, acc ->
            {node, acc}
        end)

      found
    else
      []
    end
  end

  defp upload_entry(path, meta, args) do
    name =
      case Enum.at(args, -2) do
        name when is_atom(name) and not is_nil(name) -> name
        _other -> :computed
      end

    {"#{path}:#{meta[:line]}", {path, name}, accept_of(List.last(args))}
  end

  defp accept_of(opts) when is_list(opts) do
    case Keyword.get(opts, :accept) do
      :any -> :any
      {:sigil_w, _, [{:<<>>, _, [words]}, _modifiers]} -> String.split(words)
      list when is_list(list) -> if Enum.all?(list, &is_binary/1), do: list, else: :computed
      _other -> :computed
    end
  end

  defp accept_of(_opts), do: :computed

  defp intake_violations(source, path) do
    {_ast, found} =
      source
      |> SourceAliases.resolve()
      |> Macro.prewalk([], fn node, acc ->
        {node, hits} = intake_hit(node, path)
        {node, acc ++ hits}
      end)

    found
  end

  # A node to go on reading, and what it is refused for. A call goes on without
  # its function's name, which is no module (`Enum.zip`).
  defp intake_hit({:__aliases__, meta, segments} = node, path) do
    name = Macro.to_string(node)

    cond do
      Enum.take(segments, 2) == [:Plug, :Upload] ->
        {node, ["#{path}:#{meta[:line]}: Plug.Upload takes a raw multipart file"]}

      Enum.any?(segments, &(&1 in @decoder_aliases)) and not exempt?(path, name) ->
        {node, ["#{path}:#{meta[:line]}: #{name} decodes XML or a workspace"]}

      true ->
        {node, []}
    end
  end

  defp intake_hit({{:., meta, [module, fun]}, _, args}, path) when module in @erlang_decoders do
    if fun in @decoders[module],
      do: {args, []},
      else: {args, ["#{path}:#{meta[:line]}: :#{module}.#{fun} decodes XML or a workspace"]}
  end

  defp intake_hit({{:., meta, [module, fun]}, _, args}, path) when is_atom(fun) do
    if fun in [:read_part_headers, :read_part_body],
      do: {args, ["#{path}:#{meta[:line]}: #{fun} reads a multipart file off the connection"]},
      else: {[module | args], []}
  end

  defp intake_hit(module, path) when module in @erlang_decoders,
    do: {module, ["#{path}: :#{module} is handed on, a decoder of XML or a workspace"]}

  defp intake_hit(node, _path), do: {node, []}

  defp exempt?(path, module) do
    case @decoder_exemptions do
      %{^path => %{modules: modules}} -> module in modules
      _none -> false
    end
  end

  # `{path, parser}` for every body parser a source plugs: an atom as written, a
  # module of its own by its name, `:computed` where the source does not say or
  # Plug.Parsers is used otherwise than plugged.
  defp body_parsers(source, path) do
    if source =~ "Parsers" do
      {_ast, found} =
        source
        |> SourceAliases.resolve()
        |> Macro.prewalk([], fn
          {:plug, _, [{:__aliases__, _, [:Plug, :Parsers]} | opts]}, acc ->
            {:plugged, acc ++ plugged(opts)}

          {:__aliases__, _, [:Plug, :Parsers, :MULTIPART]}, acc ->
            {:parser, acc ++ [:multipart]}

          {:__aliases__, _, [:Plug, :Parsers]}, acc ->
            {:parser, acc ++ [:computed]}

          node, acc ->
            {node, acc}
        end)

      Enum.map(found, &{path, &1})
    else
      []
    end
  end

  defp plugged([[{_key, _value} | _] = opts]) do
    case opts[:parsers] do
      [_ | _] = parsers -> Enum.map(parsers, &parser_name/1)
      _unread -> [:computed]
    end
  end

  defp plugged(_opts), do: [:computed]

  defp parser_name({:__aliases__, _, segments}), do: Enum.join(segments, ".")
  defp parser_name({parser, _options}), do: parser_name(parser)
  defp parser_name(parser) when is_atom(parser), do: parser
  defp parser_name(_computed), do: :computed

  defp refused_parsers(parsers),
    do: Enum.reject(parsers, fn {_path, parser} -> parser in @allowed_parsers end)

  # An acronym fused to the next word splits off it first (`XMLParser` reads
  # as ["xml", "parser"]), as Elixir spells acronyms; `xml` is distinctive
  # enough to match inside a token too (`PPXMLImport` reads as ["ppxml",
  # "import"], two acronyms no tokenizer can part).
  defp xml_name?(name) do
    name
    |> String.replace(~r/([A-Z]+)([A-Z][a-z])/, "\\1_\\2")
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
    |> String.downcase()
    |> String.split(~r/[^a-z0-9]+/, trim: true)
    |> Enum.any?(&String.contains?(&1, "xml"))
  end

  # --- sources -------------------------------------------------------------

  defp lib_sources, do: Path.wildcard("lib/**/*.ex")
  defp web_sources, do: Path.wildcard("lib/portfolixir_web/**/*.ex")
end
