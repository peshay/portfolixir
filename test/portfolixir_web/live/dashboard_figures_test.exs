defmodule PortfolixirWeb.Live.DashboardFiguresTest do
  # The components every widget draws its figures with (ADR-0062's third
  # amendment of 2027-01-01, points 2 and 3; DESIGN.md → "Figures: one set of
  # rules"; board ux-design-2027-01-01-sprint46/01 and 03). Their markup; what
  # the browser makes of it is measured in the browser.
  # Synthetic figures only.
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  defp drawn(rendered), do: rendered |> rendered_to_string() |> Floki.parse_fragment!()
  defp text(doc), do: doc |> Floki.text() |> String.split() |> Enum.join(" ")

  # User story (Sprint 46 F3; the amendment's point 2):
  # As the operator who reads an overview,
  # I want its amounts without cents and the exact one within reach,
  # so that the overview stays quiet and no cent is lost.
  #
  # Acceptance criteria:
  # - The amount in whole units is drawn, hidden from a screen reader, which
  #   reads the exact amount; the tooltip says it too.
  # - A signed amount carries its sign in both, and with `tone` the colour of
  #   the sign it is drawn with: one that reads 0 has none, whatever its cents.
  # - A missing amount is an em dash, without a tooltip.
  # - In the privacy mode it is the bar alone: no digit in the tooltip either.
  describe "whole_amount/1" do
    defp whole(attrs) do
      assigns = Map.merge(%{value: nil, signed: false, tone: false}, Map.new(attrs))

      drawn(~H"<Figures.whole_amount value={@value} signed={@signed} tone={@tone} />")
    end

    defp parts(doc) do
      %{
        seen: text(Floki.find(doc, "[aria-hidden='true']")),
        read: text(Floki.find(doc, ".whole-amount__exact")),
        title: Floki.attribute(doc, "title"),
        class: doc |> Floki.attribute("class") |> hd() |> String.split()
      }
    end

    test "draws whole units and keeps the exact amount for a tooltip and a screen reader" do
      assert parts(whole(value: Decimal.new("1753898.12"))) == %{
               seen: "1.753.898",
               read: "1.753.898,12",
               title: ["1.753.898,12"],
               class: ["whole-amount"]
             }
    end

    test "a signed amount takes the colour of the sign it is drawn with" do
      for {value, seen, read, tone} <- [
            {"142977.46", "+142.977", "+142.977,46", ["is-positive"]},
            {"-21930.4", "-21.930", "-21.930,40", ["is-negative"]},
            {"0.42", "0", "+0,42", []}
          ] do
        figure = parts(whole(value: Decimal.new(value), signed: true, tone: true))
        assert {figure.seen, figure.read, figure.class -- ["whole-amount"]} == {seen, read, tone}
      end
    end

    test "a missing amount is an em dash, a hidden one the bar alone" do
      assert whole(value: nil) |> text() == "—"
      assert Floki.attribute(whole(value: nil), "title") == []

      PrivacyMode.put(true)
      hidden = whole(value: Decimal.new("1753898.12"), signed: true, tone: true)
      assert Floki.find(hidden, ".pf-mask") |> length() == 1
      refute Floki.raw_html(hidden) =~ ~r/\d/
    end
  end
end
