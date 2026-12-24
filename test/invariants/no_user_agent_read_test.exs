defmodule Portfolixir.Invariants.NoUserAgentReadTest do
  # Sprint 31 D3 (ADR-0062 §6; plan D-1 exit criterion 4): the available
  # width picks the layout, never the device. The class — compact, medium,
  # wide — is chosen in CSS by the window's width and height, so a new
  # device falls into a class by its size and no device list stands in the
  # code. This meta-test keeps every question for the device out of the web
  # layer and the scripts it ships (inline in `layout_view.ex`, and
  # `priv/static`): the user agent and the client hints a request carries, a
  # socket's connect info, and what a script can ask the browser about the
  # machine it runs on.
  #
  # The outbound clients in `lib/portfolixir/` SET a user agent on their
  # own requests; that is no read of the operator's device, and the scan
  # covers the web layer only.
  use ExUnit.Case, async: true

  @sources ["lib/portfolixir_web/**/*.{ex,exs,heex}", "priv/static/**/*.js"]

  # What names the device: the user agent, as a header, a connect-info key or a
  # property; the client hints beside it (`sec-ch-ua-mobile`); the browser's
  # `navigator`, of which a script may ask for the clipboard and nothing else;
  # the screen behind the window; and whether the machine has a touch screen or
  # a mouse. A stylesheet may ask for a coarse pointer, to make a control larger;
  # it is not read here.
  @read ~r/user[-_]?agent|\bsec[-_]ch[-_]|\bnavigator\b(?!\.clipboard\b)|\bontouchstart\b|\bTouchEvent\b|\bscreen\.(width|height|avail|orientation)|\b(pointer|hover)\s*:\s*(coarse|fine|none|hover)\b/i

  # User story:
  # As the operator opening a dashboard on a phone, a folding phone or a
  # split screen,
  # I want the layout picked by the space the window has,
  # so that a device the code has never heard of still gets the right
  # layout.
  #
  # Acceptance criteria:
  # - No file of the web layer or of the shipped scripts asks for the device:
  #   no request header, no connect info, and of the browser's `navigator`
  #   the clipboard alone.
  # - The check finds a planted read in each of its forms (the attack
  #   case), so it checks what it says.
  test "the web layer asks nobody what device it is on" do
    files = Enum.flat_map(@sources, &Path.wildcard/1)

    # Not vacuous: the scan reads the dashboard page, the layout that ships
    # the hooks' script inline and the theme's boot script.
    assert "lib/portfolixir_web/live/dashboard_live.ex" in files
    assert "lib/portfolixir_web/layout_view.ex" in files
    assert "priv/static/theme-boot.js" in files

    offenders = for path <- files, line <- reads(File.read!(path)), do: "#{path}:#{line}"

    assert offenders == [],
           "The width picks the layout, never the device (ADR-0062 §6); remove:\n" <>
             Enum.join(offenders, "\n")
  end

  test "each way to ask for the device is refused, and the clipboard and the window are not" do
    for source <- [
          ~s|get_req_header(conn, "user-agent")|,
          ~s|get_req_header(conn, "User-Agent")|,
          ~s|websocket: [connect_info: [:user_agent]]|,
          ~s|for {"sec-ch-ua-mobile", "?1"} <- conn.req_headers, do: :compact|,
          ~s|put_resp_header(conn, "accept-ch", "Sec-CH-UA-Platform")|,
          "const phone = /iPhone/.test(navigator.userAgent);",
          "if (navigator.userAgentData.mobile) {}",
          "var phone = /iPhone|Android/.test(navigator.platform);",
          "if (window.navigator.maxTouchPoints > 1) {}",
          ~s|navigator["platform"]|,
          "const { platform } = navigator;",
          ~s|if ("ontouchstart" in window) {}|,
          "if (window.TouchEvent) {}",
          "if (window.screen.width < 600) {}",
          ~s|window.matchMedia("(pointer: coarse)").matches|
        ] do
      assert reads("first line\n" <> source) == [2], source
    end

    for source <- [
          "the width picks the layout; no device is detected",
          "navigator.clipboard.writeText(text)",
          ~s|get_req_header(conn, "sec-fetch-site")|,
          ~s|window.matchMedia("(max-width: 720px)").matches|,
          "The rest of the screen. A new line",
          ~s|el.addEventListener("touchstart", start)|
        ] do
      assert reads(source) == [], source
    end
  end

  # The lines that ask for the device.
  defp reads(source) do
    for [{at, _length} | _] <- Regex.scan(@read, source, return: :index), uniq: true do
      source |> binary_part(0, at) |> String.split("\n") |> length()
    end
  end
end
