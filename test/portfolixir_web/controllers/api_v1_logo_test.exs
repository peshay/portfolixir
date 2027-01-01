defmodule PortfolixirWeb.ApiV1LogoTest do
  # The four logo routes of one security. Which address the server may ask and
  # which image it stores is decided in Portfolixir.Catalog.LogoStore, which
  # source a discovery asks in LogoLookup. The routes run under a token with a
  # name of its own, so the journal shows who asked.
  use PortfolixirWeb.ConnCase

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.LogoFixtures, only: [png: 0, sha256: 1, stub_logo_lookup!: 1]
  import Portfolixir.StubPlug, only: [recorded: 1, send_as: 3, send_json: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_conn: 2, api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Journal

  @token String.duplicate("a", 40)
  @url "https://beacon-host.test/pixel.png"

  setup do
    tokens = Application.get_env(:portfolixir, :api_tokens)
    token = Application.fetch_env!(:portfolixir, :api_token)
    Application.put_env(:portfolixir, :api_tokens, [{"mcp", @token}, {nil, token}])
    on_exit(fn -> Application.put_env(:portfolixir, :api_tokens, tokens) end)

    dir = answer!(&send_as(&1, "image/png", png()))
    %{dir: dir, security: create_security!(name: "Lanzhuo Inc.", asset_class: "equity")}
  end

  defp answer!(answer), do: stub_logo_lookup!(recorded(answer))

  defp ask(conn, method, security, path \\ "", body \\ %{}) do
    conn
    |> api_conn(@token)
    |> dispatch(
      @endpoint,
      method,
      "/api/v1/securities/#{security.id}/logo#{path}",
      Jason.encode!(body)
    )
  end

  defp data(conn), do: conn |> json_response(200) |> Map.fetch!("data")

  # Who wrote the security last, and its logo's attributes after it.
  defp last_write(security) do
    [entry | _] =
      Journal.list_entries(resource_type: "security", resource_id: to_string(security.id))

    logo = Map.filter(entry.after["attributes"], fn {key, _} -> key =~ "logo" end)
    {entry.operation, entry.actor_type, entry.actor_label, logo}
  end

  # User story:
  # As an API client (or the operator's agent), I want to read a security's
  # logo status, set a manual logo from a URL, remove it, and trigger
  # re-discovery, so logo coverage can be managed without shell access.
  test "a security without a logo reads as having none", %{conn: conn, security: security} do
    assert conn |> ask(:get, security) |> data() == %{
             "security_id" => security.id,
             "path" => nil,
             "source" => nil,
             "has_logo" => false,
             "locked" => false,
             "file_missing" => false
           }
  end

  # User story (security review 2026-10-12, H61):
  # As the operator who gives an agent its own named API token,
  # I want a manual logo override, a logo removal and a logo rediscovery
  # journaled under the token that asked for them, with the host the override
  # was fetched from,
  # so that the journal says which credential sent the instance to which host.
  test "PUT stores the image of a URL as a locked manual logo", %{
    conn: conn,
    security: security,
    dir: dir
  } do
    assert conn |> ask(:put, security, "", %{logo: %{url: @url}}) |> data() == %{
             "security_id" => security.id,
             "path" => "/security_logos/#{security.id}.png",
             "source" => "manual",
             "has_logo" => true,
             "locked" => true,
             "file_missing" => false
           }

    assert File.read!(Path.join(dir, "#{security.id}.png")) == png()

    assert last_write(security) ==
             {:update, :api_token_rw, "mcp",
              %{
                "logo_path" => "/security_logos/#{security.id}.png",
                "logo_source" => "manual",
                "logo_source_host" => "beacon-host.test",
                "logo_sha256" => sha256(png()),
                "logo_locked" => true
              }}
  end

  test "DELETE removes the logo and keeps the choice of having none", %{
    conn: conn,
    security: security,
    dir: dir
  } do
    opts = Application.fetch_env!(:portfolixir, :logo_discovery_opts)
    {:ok, _} = Catalog.set_logo_override(Actor.owner_ui(), security, @url, opts)

    assert %{"has_logo" => false, "locked" => true, "path" => nil, "source" => nil} =
             conn |> ask(:delete, security) |> data()

    assert File.ls!(dir) == []

    assert last_write(security) ==
             {:update, :api_token_rw, "mcp", %{"logo_locked" => true}}
  end

  test "a discovery asked for answers whether it found a logo", %{conn: conn} do
    {:ok, coin} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Synthetic Coin",
        currency_code: "USD",
        asset_class: "crypto",
        provider: "coingecko",
        online_id: "synthetic-coin"
      })

    # What the coin's image host answers; the source names the image.
    discover = fn image_host ->
      answer!(fn
        %{host: "api.coingecko.com"} = conn ->
          send_json(conn, %{image: %{large: "https://coingecko/synthetic.png"}})

        conn ->
          image_host.(conn)
      end)

      conn |> ask(:post, coin, "/discover") |> data()
    end

    image = &send_as(&1, "image/png", png())

    {failed, log} = with_log(fn -> discover.(&send_as(&1, "text/html", "<html/>")) end)
    assert %{"result" => "failed", "has_logo" => false} = failed
    assert log =~ "logo download failed for security ##{coin.id}"

    assert %{"result" => "updated", "source" => "coingecko", "has_logo" => true} =
             discover.(image)

    assert {:update, :api_token_rw, "mcp", %{"logo_source" => "coingecko"}} = last_write(coin)

    {:ok, _} = Catalog.remove_logo(Actor.owner_ui(), Catalog.get_security!(coin.id))
    assert %{"result" => "no_source", "has_logo" => false, "locked" => true} = discover.(image)
  end

  # User story (#762):
  # As an operator whose agent can call the logo endpoint,
  # I want a refused URL answered with a fixed message,
  # so that the endpoint is neither a way into my network nor an oracle for
  # what is there.
  #
  # Acceptance criteria:
  # - A refusal is a 422 whose message names no host, address, status or
  #   inspected term, and stores nothing.
  test "a refused PUT says why in a fixed message", %{conn: conn, security: security} do
    png = &send_as(&1, "image/png", png())
    not_allowed = %{"logo" => ["image URL not allowed: use a public https address"]}

    refusals = [
      {"no URL", %{logo: %{}}, png, %{"url" => ["is required"]}},
      {"a blank URL", %{url: " "}, png, %{"url" => ["is required"]}},
      {"an internal host", %{url: "https://internal.test/logo.png"}, png, not_allowed},
      {"plain http", %{url: "http://example.test/logo.png"}, png, not_allowed},
      {"a metadata host", %{url: "https://meta.test/x"}, png, not_allowed},
      {"a page, not an image", %{url: "https://example.test/page.html"},
       &send_as(&1, "text/html", "<html/>"), %{"logo" => ["unsupported image type"]}},
      {"an image over 256 KB", %{url: "https://example.test/logo.png"},
       &send_as(&1, "image/png", png() <> :binary.copy(<<0>>, 256 * 1024)),
       %{"logo" => ["image is too large"]}},
      {"a host that does not answer", %{url: "https://example.test/logo.png"},
       &Req.Test.transport_error(&1, :econnrefused),
       %{"logo" => ["could not download the image"]}}
    ]

    for {name, body, answer, errors} <- refusals do
      dir = answer!(answer)
      refused = conn |> ask(:put, security, "", body) |> json_response(422)
      assert {name, refused, File.ls!(dir)} == {name, %{"errors" => errors}, []}
    end

    refute Catalog.logo_status(Catalog.get_security!(security.id)).has_logo
  end

  # User story (#933, review pass 1):
  # As the agent maintaining the catalog over the API,
  # I want a stored logo whose file is gone read as such and listed among the
  # securities without a logo,
  # so that I can tell the operator which logos will be fetched again and
  # which manual ones to upload again.
  #
  # Acceptance criteria:
  # - The logo read carries file_missing: false for a logo with its file, true
  #   for a marked one, whose has_logo is false while path, source and locked
  #   stay as stored.
  # - logo_status=missing and data_quality=missing_logo list a marked
  #   discovered and a marked manual logo; logo_status=present lists neither;
  #   the "no logo" choice is in none of them.
  test "a logo whose file is gone reads file_missing and is listed as missing", %{
    conn: conn,
    security: manual,
    dir: dir
  } do
    stored = fn security, attrs ->
      path = "/security_logos/#{security.id}.png"
      {:ok, security} = Catalog.put_logo_attributes(security, Map.put(attrs, "logo_path", path))
      security
    end

    stored.(manual, %{"logo_source" => "manual", "logo_locked" => true})
    stored.(create_security!(name: "Discovered AG"), %{"logo_source" => "wikipedia"})
    present = stored.(create_security!(name: "Present AG"), %{"logo_source" => "wikipedia"})
    File.write!(Path.join(dir, "#{present.id}.png"), png())

    {:ok, _} =
      Catalog.put_logo_attributes(create_security!(name: "Chosen AG"), %{"logo_locked" => true})

    assert {:ok, %{marked: 2}} = Catalog.LogoStore.reconcile_missing_files(storage_dir: dir)

    assert conn |> ask(:get, manual) |> data() == %{
             "security_id" => manual.id,
             "path" => "/security_logos/#{manual.id}.png",
             "source" => "manual",
             "has_logo" => false,
             "locked" => true,
             "file_missing" => true
           }

    assert %{"has_logo" => true, "file_missing" => false} =
             conn |> ask(:get, present) |> data()

    names = fn query ->
      "/api/v1/securities?#{query}" |> api_data() |> Enum.map(& &1["name"]) |> Enum.sort()
    end

    assert names.("logo_status=missing") == ["Discovered AG", "Lanzhuo Inc."]
    assert names.("data_quality=missing_logo") == ["Discovered AG", "Lanzhuo Inc."]
    assert names.("logo_status=present") == ["Present AG"]
  end
end
