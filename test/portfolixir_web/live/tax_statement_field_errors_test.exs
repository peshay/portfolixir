defmodule PortfolixirWeb.TaxStatementFieldErrorsTest do
  use PortfolixirWeb.ConnCase, async: true

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Tax
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.TaxLive

  defp german(conn),
    do:
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

  defp submit(view, holder) do
    view
    |> form("#tax-statement-form", %{
      "statement" => %{
        "holder" => holder,
        "institution" => "Example Bank",
        "as_of" => "2025-12-31",
        "taxable_income" => "100.00"
      }
    })
    |> render_submit()
  end

  # The note's message, after its severity word.
  defp note_text(view) do
    view
    |> element("#tax-form-error")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> List.last()
  end

  # User story (security review 2026-10-12, H36):
  # As the operator recording a tax statement,
  # I want a taxpayer name the database cannot hold answered on the form,
  # so that my input stays and the problem note names the field in words,
  # instead of the page stopping.
  #
  # Acceptance criteria:
  # - A holder with a NUL keeps the page alive, stores nothing, and the
  #   problem note reads "<label>: <message>" in the page's language, the
  #   label being the holder field's own ("Taxpayer").
  # - The holder field carries aria-invalid and points at the note.
  # - Every field the statement form can be refused on reads under a label,
  #   never its raw key.
  test "a holder with a NUL is a field error on the form, in English", %{conn: conn} do
    Process.flag(:trap_exit, true)
    {:ok, view, _html} = live(conn, "/tax?holder=Owner&year=2025")

    {_result, _log} = with_log(fn -> submit(view, "Guest\u0000") end)

    assert Process.alive?(view.pid)
    assert Tax.list_snapshots(tax_year: 2025) == []

    assert note_text(view) == "Taxpayer: must not contain control characters or line breaks"

    assert has_element?(
             view,
             ~s{#tax-statement-form input[name="statement[holder]"][aria-invalid="true"][aria-describedby="tax-form-error"]}
           )
  end

  test "the same refusal reads in German", %{conn: conn} do
    Process.flag(:trap_exit, true)
    {:ok, view, _html} = live(german(conn), "/tax?holder=Owner&year=2025")

    {_result, _log} = with_log(fn -> submit(view, "Guest\u0000") end)

    assert note_text(view) ==
             "Steuerpflichtige Person: darf keine Steuerzeichen und keine Zeilenumbrüche enthalten"
  end

  # User story (security review 2026-10-12, H36; board 07 frame 3):
  # As the operator whose statement was refused,
  # I want the form to keep what I typed,
  # so that I correct the one field instead of typing the statement again.
  #
  # Acceptance criteria:
  # - After a refused submit the form shows the posted holder, institution,
  #   date, amounts and note, not the defaults.
  test "a refused statement keeps what was typed", %{conn: conn} do
    Process.flag(:trap_exit, true)
    {:ok, view, _html} = live(conn, "/tax?holder=Owner&year=2025")

    {_result, _log} =
      with_log(fn ->
        view
        |> form("#tax-statement-form", %{
          "statement" => %{
            "holder" => "Guest\u0000",
            "institution" => "Example Bank",
            "as_of" => "2025-12-31",
            "taxable_income" => "1234.56",
            "loss_pot_equities" => "250",
            "note" => "Synthetic note"
          }
        })
        |> render_submit()
      end)

    assert has_element?(view, "#tax-form-error")

    value = fn name ->
      view
      |> element(~s{#tax-statement-form input[name="statement[#{name}]"]})
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.attribute("value")
    end

    assert value.("institution") == ["Example Bank"]
    assert value.("as_of") == ["2025-12-31"]
    assert value.("taxable_income") == ["1234.56"]
    assert value.("loss_pot_equities") == ["250"]
    assert value.("note") == ["Synthetic note"]
    assert [holder] = value.("holder")
    assert String.starts_with?(holder, "Guest")
  end

  # User story:
  # As the operator correcting a recorded statement,
  # I want a bank left blank answered on the form,
  # so that I fill the field in instead of losing the page.
  #
  # Acceptance criteria:
  # - A correction whose bank is one space, which the browser's own required
  #   check lets through, keeps the page alive and names the field in words.
  # - The recorded statement is unchanged.
  test "a correction with a blank bank is a field error on the form", %{conn: conn} do
    Process.flag(:trap_exit, true)

    {:ok, recorded} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        %{institution: "Sample Bank", holder: "Guest", tax_year: 2025, as_of: ~D[2025-12-31]},
        today: ~D[2026-01-15]
      )

    {:ok, stored} = Tax.fetch_snapshot(recorded.id)

    {:ok, view, _html} = live(conn, "/tax?holder=Guest&year=2025")
    render_click(view, "edit_statement", %{"id" => to_string(stored.id)})

    {refused, _log} =
      with_log(fn ->
        try do
          view
          |> form("#tax-statement-form", %{"statement" => %{"institution" => " "}})
          |> render_submit()

          note_text(view)
        catch
          :exit, {{reason, _stacktrace}, _call} -> {:page_stopped, reason}
        end
      end)

    assert refused == "Institution: can't be blank"
    assert Tax.list_snapshots(tax_year: 2025) == [stored]
  end

  test "every field the statement form can be refused on has a label, not its raw key" do
    fields =
      [:institution, :holder, :tax_year, :as_of, :church_tax_rate, :note] ++
        StatementSnapshot.money_fields()

    raw = for field <- fields, TaxLive.form_error_label(field) == to_string(field), do: field
    assert raw == []
  end
end
