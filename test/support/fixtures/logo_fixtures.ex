defmodule Portfolixir.LogoFixtures do
  @moduledoc "An image, and the logo lookup answered by a stub, its files in a folder of the test."

  import ExUnit.Callbacks, only: [on_exit: 1]

  alias Portfolixir.Catalog.LogoStore

  # 1x1 PNG
  @png <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8,
         6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120, 156, 99, 250, 207, 0, 0,
         0, 3, 0, 1, 5, 12, 60, 192, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130>>

  @doc "The bytes of a PNG of one pixel."
  @spec png() :: binary()
  def png, do: @png

  @doc "What the logo store reads of a JPEG: its first bytes."
  @spec jpeg() :: binary()
  def jpeg, do: <<0xFF, 0xD8, 0xFF, 0xE0, 0, 16>>

  @doc "What the logo store reads of a WebP: its first bytes."
  @spec webp() :: binary()
  def webp, do: "RIFF" <> <<0, 0, 0, 0>> <> "WEBPVP8 "

  @doc "The digest the logo bookkeeping keeps of a stored image."
  @spec sha256(binary()) :: String.t()
  def sha256(image), do: :sha256 |> :crypto.hash(image) |> Base.encode16(case: :lower)

  @doc "Creates a folder for stored logos and answers its path; it goes with the test."
  @spec logo_dir!() :: Path.t()
  def logo_dir! do
    dir = Path.join(System.tmp_dir!(), "portfolixir-logos-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    dir
  end

  @doc """
  Stores a PNG under a name of its own in the folder the application serves
  logos from; answers the file's name. It goes with the test.
  """
  @spec store_logo!() :: String.t()
  def store_logo! do
    dir = LogoStore.storage_dir()
    File.mkdir_p!(dir)
    file = "#{System.unique_integer([:positive])}.png"
    path = Path.join(dir, file)
    File.write!(path, @png)
    on_exit(fn -> File.rm(path) end)
    file
  end

  @doc """
  Has the application ask `req` for logos (`Portfolixir.StubPlug.recorded/1`)
  and store them in a `logo_dir!/0`, whose path it answers. Sets the
  application's environment: for an `async: false` module.
  """
  @spec stub_logo_lookup!(keyword()) :: Path.t()
  def stub_logo_lookup!(req) when is_list(req) do
    dir = logo_dir!()
    prior = Application.get_env(:portfolixir, :logo_discovery_opts, [])
    Application.put_env(:portfolixir, :logo_discovery_opts, req: req, storage_dir: dir)
    on_exit(fn -> Application.put_env(:portfolixir, :logo_discovery_opts, prior) end)
    dir
  end
end
