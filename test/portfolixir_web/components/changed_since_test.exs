defmodule PortfolixirWeb.ChangedSinceTest do
  # The parser asks the database where a delta read stands.
  use Portfolixir.DataCase, async: true

  alias PortfolixirWeb.ChangedSince

  # User story (#731):
  # As a local portfolio maintainer following a link an agent handed over,
  # I want its `since` read as the API reads it, and a garbled one read as no
  # cut at all,
  # so that the page shows the slice the agent read, and a stale or mistyped
  # link never narrows the list behind my back.
  test "parse/1 reads a day or an instant, and nothing else" do
    for {row, params, cut} <- [
          {"a day", %{"since" => "2026-02-01"}, ~N[2026-02-01 00:00:00]},
          {"an instant", %{"since" => "2026-02-01T08:30:00Z"}, ~N[2026-02-01 08:30:00]},
          {"an instant elsewhere", %{"since" => "2026-02-01T08:30:00+02:00"},
           ~N[2026-02-01 06:30:00]},
          {"an instant without a zone", %{"since" => "2026-02-01T08:30:00"},
           ~N[2026-02-01 08:30:00]},
          {"none", %{}, nil},
          {"an empty one", %{"since" => ""}, nil},
          {"a word", %{"since" => "lots"}, nil},
          {"a day that does not exist", %{"since" => "2026-02-30"}, nil},
          {"a year the database cannot hold", %{"since" => "-0001-02-01"}, nil},
          {"a list", %{"since" => ["2026-02-01"]}, nil}
        ] do
      since = ChangedSince.parse(params)
      assert (since && since.cut) == cut, row
      if since, do: assert(since.raw == params["since"], row)
    end
  end

  # User story (Sprint 19 U3 review, finding 3):
  # As a German-speaking operator who narrowed a list to what changed since
  # a day,
  # I want the note that says so to name the day as DD.MM.YYYY,
  # so that "Geändert seit 2026-09-30 (UTC)" stops being the one ISO date on
  # the page; a full instant an agent's link carries is said as given.
  test "cut_label/1 names a day in the page's language and an instant as given" do
    for {row, locale, raw, label} <- [
          {"a day, in German", "de", "2026-09-30", "30.09.2026"},
          {"a day, in English", "en", "2026-09-30", "2026-09-30"},
          {"an instant, in German", "de", "2026-09-30T12:00:00Z", "2026-09-30T12:00:00Z"}
        ] do
      read = fn -> ChangedSince.cut_label(%{raw: raw}) end
      assert Gettext.with_locale(PortfolixirWeb.Gettext, locale, read) == label, row
    end
  end
end
