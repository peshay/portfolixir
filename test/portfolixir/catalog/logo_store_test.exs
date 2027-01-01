defmodule Portfolixir.Catalog.LogoStoreTest do
  # One logo per security: what the store takes, from where, and what it keeps
  # when a store, a replacement or a lookup fails. What it does about files
  # gone from the disk is in `logo_store_reconcile_test.exs`. Swaps the
  # configured logo directory: not async.
  use Portfolixir.DataCase, async: false

  import Portfolixir.LogoFixtures, only: [jpeg: 0, logo_dir!: 0, png: 0, sha256: 1, webp: 0]

  import Portfolixir.StubPlug,
    only: [recorded: 1, requests: 0, send_as: 3, send_as: 4, send_json: 2]

  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Journal

  @url "https://example.test/logo.png"

  setup do
    %{dir: logo_dir!(), security: create_security!(name: "Arbolia Inc.")}
  end

  # User story (the dispatcher story; security review 2026-10-12, H52):
  # As the operator whose securities list shows logos,
  # I want each image downloaded once and kept as the security's one file,
  # so that the list asks no third party at render time, and a replaced image
  # is not still served under its old name.
  #
  # Acceptance criteria:
  # - A discovery's download, an override's and an upload take PNG, JPEG and
  #   WebP, and each lands as `<id>.<extension>`, its path on the security.
  # - A logo stored under a new extension leaves no other file of that
  #   security, and never touches another's.
  test "each image type is stored under its extension as the security's one file",
       %{dir: dir, security: security} do
    other = create_security!(name: "Brindle AG")
    {:ok, _} = upload(other, png(), "image/png", dir)

    for {way, store} <- ways(security, dir),
        {type, bytes, ext} <- [
          {"image/png", png(), "png"},
          {"image/jpeg", jpeg(), "jpg"},
          {"image/webp", webp(), "webp"},
          {"image/jpg", jpeg(), "jpg"}
        ] do
      assert {way, type, elem(store.(bytes, type), 0)} == {way, type, :ok}

      assert {way, type, stored(security).attributes["logo_path"], files(dir)} ==
               {way, type, "/security_logos/#{security.id}.#{ext}",
                %{"#{security.id}.#{ext}" => bytes, "#{other.id}.png" => png()}}
    end
  end

  test "the store takes PNG, JPEG and WebP under their own types, and no other" do
    # The type table spells JPEG one way; servers send the other too.
    types = ["image/jpg" | Map.keys(MIME.known_types())]
    accepted = Enum.filter(types, &(LogoStore.upload_content_type(&1, "logo.png") == &1))
    assert Enum.sort(accepted) == ~w(image/jpeg image/jpg image/png image/webp)

    assert LogoStore.upload_accept() == ~w(.jpeg .jpg .png .webp)

    extensions = MIME.known_types() |> Map.values() |> List.flatten() |> Enum.uniq()

    served =
      Enum.filter(extensions, &match?({:ok, _, _}, LogoStore.served_file("42.#{&1}", "/l")))

    assert Enum.sort(served) == ~w(jpg png webp)
  end

  # User story (#763):
  # As an operator,
  # I want stored logo bytes checked by their first bytes and not only by the
  # Content-Type header,
  # so that a page or a script labelled image/png is never written next to
  # the app's assets.
  #
  # Acceptance criteria:
  # - An image of another type is refused with its own header, and so are
  #   bytes that are not what an allowed header says; whichever way they
  #   come in, nothing is stored and the logo is not locked.
  test "bytes of another type, or not of the type the header names, are refused",
       %{dir: dir, security: security} do
    svg = ~S|<svg xmlns="http://www.w3.org/2000/svg"><script>alert("x")</script></svg>|

    rows = [
      {"a GIF", "image/gif", "GIF89a" <> <<1, 0, 1, 0, 0, 0, 0>>},
      {"a BMP", "image/bmp", "BM" <> <<0::size(192)>>},
      {"a TIFF", "image/tiff", "II" <> <<42, 0, 8, 0, 0, 0>>},
      {"an AVIF", "image/avif", <<0, 0, 0, 28>> <> "ftypavif"},
      {"an icon", "image/vnd.microsoft.icon", <<0, 0, 1, 0, 1, 0>>},
      {"an SVG", "image/svg+xml", svg},
      {"a PDF", "application/pdf", "%PDF-1.7"},
      {"a page", "text/html", "<html/>"},
      {"a page labelled PNG", "image/png", "<html><script>alert(1)</script></html>"},
      {"a PNG labelled JPEG", "image/jpeg", png()},
      {"a PNG labelled WebP", "image/webp", png()}
    ]

    answers =
      for {what, type, bytes} <- rows,
          {way, store} <- ways(security, dir),
          do: {what, way, store.(bytes, type)}

    refused = {:error, :unsupported_content_type}
    assert Enum.reject(answers, fn {_what, _way, answer} -> answer == refused end) == []
    assert files(dir) == %{}
    assert stored(security).attributes == security.attributes
  end

  test "an image takes at most 256 KiB, whichever way it comes in",
       %{dir: dir, security: security} do
    cap = 256 * 1024
    assert LogoStore.upload_max_bytes() == cap
    image = fn size -> png() <> :binary.copy(<<0>>, size - byte_size(png())) end

    for {way, store} <- ways(security, dir) do
      assert store.(image.(cap + 1), "image/png") == {:error, :too_large}, way
      assert File.ls!(dir) == [], way

      assert {way, elem(store.(image.(cap), "image/png"), 0)} == {way, :ok}
      assert File.stat!(Path.join(dir, "#{security.id}.png")).size == cap, way
      File.rm!(Path.join(dir, "#{security.id}.png"))
    end
  end

  # User story:
  # As a maintainer watching the securities list during a large import,
  # I want a freshly discovered logo to replace the initials without a reload,
  # so that I see the list fill up.
  #
  # Acceptance criteria:
  # - The download's path and source are on the security, which stays open to
  #   discovery; the store broadcasts the security's id.
  test "a discovered logo names its source, is not locked, and is broadcast",
       %{dir: dir, security: %{id: id} = security} do
    :ok = LogoStore.subscribe()

    assert {:ok, updated} =
             LogoStore.download_and_store(security, @url, :wikipedia, opts(png(), dir))

    assert updated.attributes == %{
             "logo_path" => "/security_logos/#{id}.png",
             "logo_source" => "wikipedia",
             "logo_sha256" => sha256(png())
           }

    assert stored(security).attributes == updated.attributes
    assert_received {:security_logo_updated, ^id}
  end

  # User story:
  # As a maintainer whose security has no automatic logo (an exotic title),
  # I want to paste an image URL or upload a file and have it stick,
  # so that background discovery never overwrites my manual choice.
  test "an override and an upload are manual, locked and broadcast",
       %{dir: dir, security: %{id: id} = security} do
    :ok = LogoStore.subscribe()
    owner = Actor.owner_ui()

    manual = fn image ->
      %{
        "logo_path" => "/security_logos/#{id}.png",
        "logo_source" => "manual",
        "logo_sha256" => sha256(image),
        "logo_locked" => true
      }
    end

    assert {:ok, overridden} =
             LogoStore.store_manual_override(owner, security, @url, opts(png(), dir))

    assert overridden.attributes == Map.put(manual.(png()), "logo_source_host", "example.test")
    assert stored(security).attributes == overridden.attributes
    assert_received {:security_logo_updated, ^id}

    assert {:ok, uploaded} = upload(security, png() <> "uploaded", "image/png", dir)
    assert uploaded.attributes == manual.(png() <> "uploaded")
    assert stored(security).attributes == uploaded.attributes
    assert files(dir) == %{"#{id}.png" => png() <> "uploaded"}
    assert_received {:security_logo_updated, ^id}
  end

  # User story:
  # As a maintainer, I want to remove a wrong or unwanted logo and have the
  # row fall back to initials, with discovery leaving it alone afterwards.
  test "a removal deletes the file, clears path and source, locks, and is broadcast",
       %{dir: dir, security: %{id: id} = security} do
    {:ok, with_logo} =
      LogoStore.store_manual_override(Actor.owner_ui(), security, @url, opts(png(), dir))

    assert Map.keys(files(dir)) == ["#{id}.png"]
    :ok = LogoStore.subscribe()

    assert {:ok, removed} =
             LogoStore.remove_logo(Actor.owner_ui(), with_logo, storage_dir: dir)

    assert removed.attributes == %{"logo_locked" => true}
    assert stored(security).attributes == removed.attributes
    assert files(dir) == %{}
    assert_received {:security_logo_updated, ^id}
  end

  # User story (security review 2026-10-12, H52, review note):
  # As the operator whose logo is being replaced,
  # I want a replacement that cannot be written to leave my logo as it was,
  # so that a failed store never leaves the security pointing at a removed
  # file.
  test "an image that cannot be written leaves the previous logo in place",
       %{dir: dir, security: %{id: id} = security} do
    {:ok, _} = LogoStore.download_and_store(security, @url, :wikipedia, opts(png(), dir))
    before = stored(security).attributes

    # The new file's name is taken by a directory.
    File.mkdir_p!(Path.join(dir, "#{id}.jpg"))
    :ok = LogoStore.subscribe()

    for {way, store} <- ways(security, dir) do
      assert {way, elem(store.(jpeg(), "image/jpeg"), 0)} == {way, :error}
      assert {way, stored(security).attributes} == {way, before}
      # Nothing half-written stays beside it either.
      assert {way, Enum.sort(File.ls!(dir))} == {way, ["#{id}.jpg", "#{id}.png"]}
    end

    assert File.read!(Path.join(dir, "#{id}.png")) == png()
    refute_received {:security_logo_updated, ^id}
  end

  # The same story, for an image of the type already stored, which takes the
  # same name: written into the stored file, one that fails halfway would leave
  # neither the previous logo nor its own. A second name for the previous file
  # shows whether anything was written into it.
  test "an image takes the place of one of its type, never written into it",
       %{dir: dir, security: %{id: id} = security} do
    current = Path.join(dir, "#{id}.png")
    previous = Path.join(dir, "previous")
    File.write!(current, png())

    for {way, store} <- ways(security, dir) do
      before = File.read!(current)
      File.ln!(current, previous)

      assert {way, elem(store.(png() <> way, "image/png"), 0)} == {way, :ok}
      assert {way, files(dir)} == {way, %{"#{id}.png" => png() <> way, "previous" => before}}
      File.rm!(previous)
    end
  end

  # User story (#1500):
  # As the operator whose agent can replace a logo,
  # I want every image that takes another's place to leave a journal entry,
  # so that a picture changed behind the same name, source and host does not
  # change unseen, and a store that changes nothing adds no noise.
  #
  # Acceptance criteria:
  # - The bookkeeping carries the SHA-256 of the stored file, whichever way it
  #   came in; other bytes are an entry under the actor who stored them.
  # - The same bytes again, stored the same way, write no entry.
  # - A logo stored before the digest was kept gets it on its next store.
  test "an image of other bytes is journaled under its actor, the same bytes are not",
       %{dir: dir, security: %{id: id} = security} do
    written =
      for {way, store} <- ways(security, dir), image <- ["one", "two", "two"] do
        seen = length(entries(security))
        assert {way, elem(store.(png() <> image, "image/png"), 0)} == {way, :ok}
        assert files(dir) == %{"#{id}.png" => png() <> image}

        new = security |> entries() |> Enum.drop(-seen)
        {way, image, for(e <- new, do: {e.actor_type, e.after["attributes"]["logo_sha256"]})}
      end

    [one, two] = for image <- ["one", "two"], do: sha256(png() <> image)

    assert written ==
             for(
               {way, actor} <- [
                 {"a discovery's download", :system_job},
                 {"an override's download", :owner_ui},
                 {"an upload", :owner_ui}
               ],
               {image, entries} <- [
                 {"one", [{actor, one}]},
                 {"two", [{actor, two}]},
                 {"two", []}
               ],
               do: {way, image, entries}
             )

    no_digest = %{"logo_sha256" => nil, "logo_locked" => true}
    {:ok, _} = Catalog.put_logo_attributes(security, no_digest)
    {:ok, _} = upload(security, png() <> "two", "image/png", dir)
    assert stored(security).attributes["logo_sha256"] == two
  end

  # The same story, for a write the security's row refuses: a store or a
  # removal that leaves no entry leaves the files as they were.
  test "a write that is not recorded changes no file", %{dir: dir, security: security} do
    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), security)
    previous = %{"#{security.id}.png" => png(), "#{security.id}.webp" => webp()}
    for {name, bytes} <- previous, do: File.write!(Path.join(dir, name), bytes)

    remove = fn _bytes, _type ->
      LogoStore.remove_logo(Actor.owner_ui(), security, storage_dir: dir)
    end

    for {way, write} <- ways(security, dir) ++ [{"a removal", remove}] do
      assert {way, write.(png() <> "new", "image/png")} == {way, {:error, :not_found}}
      assert {way, files(dir)} == {way, previous}
    end
  end

  # User story (#763):
  # As the discovery job,
  # I want every upstream misbehaviour named as an error value,
  # so that a redirect loop, a bad status or a body without a type never
  # writes a file, changes the row or announces a logo.
  test "a download that brings no image is a named error and changes nothing",
       %{dir: dir, security: %{id: id} = security} do
    :ok = LogoStore.subscribe()

    rows = [
      {"the host is down", &send_as(&1, "text/html", "down", 503), {:http_status, 503}},
      {"no such file", &Plug.Conn.send_resp(&1, 404, ""), {:http_status, 404}},
      {"a redirect loop", &redirect(&1, @url), :too_many_redirects},
      {"no content type", &Plug.Conn.send_resp(&1, 200, png()), :unsupported_content_type}
    ]

    answers =
      for {what, answer, _reason} <- rows do
        opts = [req: recorded(answer), storage_dir: dir]
        {what, LogoStore.download_and_store(security, @url, :wikipedia, opts)}
      end

    assert answers == for({what, _answer, reason} <- rows, do: {what, {:error, reason}})
    assert files(dir) == %{}
    assert stored(security).attributes == security.attributes
    refute_received {:security_logo_updated, ^id}
  end

  # User story (#762):
  # As an operator,
  # I want a manual logo URL that points inside my network refused before any
  # connection is made,
  # so that neither I nor my agent can turn the logo feature into a probe of
  # my LAN.
  #
  # Acceptance criteria:
  # - A private, loopback or metadata address, or a plain-http URL, is
  #   refused with a policy error, no request sent and no file written.
  test "a manual URL to a non-public address is refused without a request",
       %{dir: dir, security: security} do
    for url <- [
          "https://internal.test/logo.png",
          "https://loopback.test/logo.png",
          "https://meta.test/latest/meta-data",
          "https://10.0.0.5/logo.png",
          "http://example.test/logo.png"
        ] do
      answer = LogoStore.store_manual_override(Actor.owner_ui(), security, url, opts(png(), dir))
      assert match?({:error, {:url_not_allowed, _}}, answer), "#{url}: #{inspect(answer)}"
      assert {url, requests()} == {url, []}
    end

    assert files(dir) == %{}
    assert stored(security).attributes == security.attributes
  end

  # User story (#1501):
  # As the operator whose agent can name the address an image comes from,
  # I want the journal to say who sent the instance to which host before
  # anything leaves for it,
  # so that a request that brought no image can still be traced.
  #
  # Acceptance criteria:
  # - When the request arrives its entry stands: the actor, the security and
  #   the host, nothing else of the address, whose path or query may hold a
  #   credential.
  # - It stays whatever comes back, and where a name is looked up and then
  #   refused.
  # - An address refused before anything leaves writes none, and neither does
  #   an image no address was given for.
  test "an override's host is journaled under its actor before the request leaves",
       %{dir: dir, security: %{id: id} = security} do
    agent = Actor.api_token_rw("mcp")
    test_pid = self()

    override = fn url, answer ->
      seen = fn conn ->
        send(test_pid, {:at_the_request, fetches(security)})
        answer.(conn)
      end

      opts = [req: recorded(seen), storage_dir: dir]
      elem(LogoStore.store_manual_override(agent, security, url, opts), 0)
    end

    entry = &{:create, :api_token_rw, "mcp", %{"security_id" => id, "host" => &1}}
    image = &send_as(&1, "image/png", png())
    down = &Plug.Conn.send_resp(&1, 503, "")

    assert override.("https://example.test/s3cret/logo.png?token=s3cret#s3cret", down) == :error
    assert_received {:at_the_request, [at_the_request]}
    assert at_the_request == entry.("example.test")

    assert override.("https://other.test/logo.png", image) == :ok
    assert override.("https://internal.test/logo.png", image) == :error

    recorded = Enum.map(["internal.test", "other.test", "example.test"], entry)
    assert fetches(security) == recorded

    for url <- [
          "http://example.test/logo.png",
          "https://user:s3cret@example.test/logo.png",
          "https://10.0.0.5/logo.png",
          "https://example.test;token=s3cret/logo.png"
        ] do
      assert {url, override.(url, image)} == {url, :error}
    end

    {:ok, _} = upload(security, png(), "image/png", dir)
    {:ok, _} = LogoStore.remove_logo(agent, security, storage_dir: dir)
    other = create_security!(name: "Brindle AG")
    {:ok, _} = LogoStore.download_and_store(other, @url, :wikipedia, opts(png(), dir))

    assert fetches(security) == recorded
    assert fetches(other) == []
  end

  # User story (#762):
  # As the discovery job,
  # I want an image URL confined to its provider's own image host,
  # so that a poisoned provider payload cannot send the fetch elsewhere.
  #
  # Acceptance criteria:
  # - A discovery source fetches only from the hosts configured for it (test
  #   configuration: coingecko -> "coingecko"); another host is refused
  #   without a request.
  test "a discovery source fetches from its configured hosts only",
       %{dir: dir, security: security} do
    evil = "https://evil.test/btc.png"

    assert LogoStore.download_and_store(security, evil, :coingecko, opts(png(), dir)) ==
             {:error, {:url_not_allowed, :host_not_allowed}}

    assert requests() == []

    own = "https://coingecko/btc.png"
    assert {:ok, _} = LogoStore.download_and_store(security, own, :coingecko, opts(png(), dir))
    assert requests() == [{"coingecko", "/btc.png"}]
  end

  # User story (#762):
  # As the discovery job following a Commons file redirect,
  # I want a redirect followed only when its target passes the same policy,
  # so that a redirect cannot do what a direct URL may not.
  #
  # Acceptance criteria:
  # - A redirect to an allowed public https host is followed and stored.
  # - One to a non-public address, another scheme or a host outside the
  #   source's list is refused before that request.
  test "a redirect is followed to an allowed target only", %{dir: dir, security: security} do
    redirected = fn target ->
      answer = fn
        %{request_path: "/start.png"} = conn -> redirect(conn, target)
        conn -> send_as(conn, "image/png", png())
      end

      opts = [req: recorded(answer), storage_dir: dir]
      LogoStore.download_and_store(security, "https://wikipedia/start.png", :wikipedia, opts)
    end

    for target <- [
          "https://internal.test/final.png",
          "http://wikipedia/final.png",
          "https://evil.test/final.png"
        ] do
      answer = redirected.(target)
      assert match?({:error, {:url_not_allowed, _}}, answer), "#{target}: #{inspect(answer)}"
      assert {target, requests()} == {target, [{"wikipedia", "/start.png"}]}
    end

    assert files(dir) == %{}

    assert {:ok, _} = redirected.("https://wikipedia/final.png")
    assert requests() == [{"wikipedia", "/start.png"}, {"wikipedia", "/final.png"}]
    assert files(dir) == %{"#{security.id}.png" => png()}
  end

  # User story:
  # As the operator who removes or uploads a security's logo while a "search
  # again" is still looking one up,
  # I want my decision to stand,
  # so that a lookup that started before it never overwrites it.
  #
  # Acceptance criteria:
  # - The rediscovery, handed the security as read before the decision,
  #   answers `:skip`. The logo stays as decided and locked, and the lookup
  #   leaves nothing of its own on the disk.
  test "a lookup under way does not replace what the operator decided meanwhile" do
    owner = Actor.owner_ui()

    {coin, dir} = rediscover_while("first-coin", &Catalog.remove_logo(owner, &1, storage_dir: &2))

    assert Catalog.logo_status(coin) ==
             %{path: nil, source: nil, has_logo: false, locked: true, file_missing: false}

    assert files(dir) == %{}

    uploaded = png() <> "uploaded"

    {%{id: id} = coin, dir} =
      rediscover_while("second-coin", &upload(&1, uploaded, "image/png", &2))

    path = "/security_logos/#{id}.png"

    assert Catalog.logo_status(coin) ==
             %{path: path, source: "manual", has_logo: true, locked: true, file_missing: false}

    assert files(dir) == %{"#{id}.png" => uploaded}
  end

  # E25 S2, F59: the directory is configuration, so a release keeps its logos
  # on a volume outside its own tree. Unconfigured, it is the release's own
  # priv directory, as before.
  test "stores into the configured directory, and storage_dir/0 names it",
       %{dir: dir, security: security} do
    assert LogoStore.storage_dir() ==
             Application.app_dir(:portfolixir, "priv/static/security_logos")

    previous = Application.get_env(:portfolixir, LogoStore, [])
    Application.put_env(:portfolixir, LogoStore, Keyword.put(previous, :storage_dir, dir))
    on_exit(fn -> Application.put_env(:portfolixir, LogoStore, previous) end)

    assert LogoStore.storage_dir() == dir

    assert {:ok, _} =
             LogoStore.store_manual_bytes(Actor.owner_ui(), security, png(), "image/png")

    assert files(dir) == %{"#{security.id}.png" => png()}
  end

  # User story (#933, review pass 2):
  # As the operator whose logo files are served and checked by one rule,
  # I want served_file/2 to admit exactly a security id and an extension the
  # store writes,
  # so that the route and the reconciliation can never disagree about which
  # name is a logo file.
  #
  # Acceptance criteria:
  # - "<id>.png", "<id>.jpg" and "<id>.webp" with an id of up to 18 digits
  #   map onto the directory, with their extension.
  # - A 19-digit id, an unknown or uppercase extension, a double extension, a
  #   path segment and a non-binary are :error.
  test "served_file/2 admits a security id and an extension the store writes" do
    for ext <- ~w(png jpg webp) do
      assert LogoStore.served_file("42.#{ext}", "/logos") == {:ok, "/logos/42.#{ext}", ext}
    end

    assert {:ok, _path, "png"} = LogoStore.served_file(String.duplicate("9", 18) <> ".png", "/l")

    for name <- [
          String.duplicate("9", 19) <> ".png",
          "42.svg",
          "42.jpeg",
          "42.PNG",
          "1.png.png",
          ".png",
          "../42.png",
          "42",
          42,
          nil
        ] do
      assert LogoStore.served_file(name, "/logos") == :error, inspect(name)
    end
  end

  # Each way an image comes into the store, no option handed in but the
  # folder and the stub. Discovery comes first: the other two lock the logo.
  defp ways(security, dir) do
    [
      {"a discovery's download",
       &LogoStore.download_and_store(security, @url, :wikipedia, opts(&1, dir, &2))},
      {"an override's download",
       &LogoStore.store_manual_override(Actor.owner_ui(), security, @url, opts(&1, dir, &2))},
      {"an upload", &upload(security, &1, &2, dir)}
    ]
  end

  # Searches again for a coin's logo; `decide` runs while the source is asked.
  defp rediscover_while(online_id, decide) do
    dir = logo_dir!()

    {:ok, coin} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Synthetic Coin",
        currency_code: "USD",
        provider: "coingecko",
        asset_class: "crypto",
        online_id: online_id
      })

    refute Catalog.logo_status(coin).locked

    answer = fn
      %{host: "api.coingecko.com"} = conn ->
        {:ok, _} = decide.(coin, dir)
        send_json(conn, %{"image" => %{"large" => "https://coingecko/synthetic.png"}})

      conn ->
        send_as(conn, "image/png", png() <> "discovered")
    end

    opts = [req: recorded(answer), storage_dir: dir]
    assert Catalog.rediscover_logo(Actor.owner_ui(), coin, opts) == :skip
    assert List.last(requests()) == {"coingecko", "/synthetic.png"}
    {stored(coin), dir}
  end

  defp opts(bytes, dir, type \\ "image/png"),
    do: [req: recorded(&send_as(&1, type, bytes)), storage_dir: dir]

  defp upload(security, bytes, type, dir),
    do: LogoStore.store_manual_bytes(Actor.owner_ui(), security, bytes, type, storage_dir: dir)

  defp redirect(conn, target),
    do: conn |> Plug.Conn.put_resp_header("location", target) |> Plug.Conn.send_resp(302, "")

  defp stored(security), do: Catalog.get_security!(security.id)

  defp entries(security),
    do: Journal.list_entries(resource_type: "security", resource_id: to_string(security.id))

  # The image requests journaled for the security, newest first.
  defp fetches(security) do
    for e <- Journal.list_entries(resource_type: "logo_fetch", resource_id: "#{security.id}"),
        do: {e.operation, e.actor_type, e.actor_label, e.after}
  end

  defp files(dir), do: Map.new(File.ls!(dir), &{&1, File.read!(Path.join(dir, &1))})
end
